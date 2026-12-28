local _, NS = ...

-- The public API's facades (see PublicAPI.lua): the scope and client
-- methods callers use, the versioned API table, and the lifecycle hooks
-- that sync registered clients with the skin's state.
local PublicAPI = NS.PublicAPI
local API = PublicAPI.API
-- PublicAPI.lua's private state and helpers: taken off NS again, so no
-- other addon can reach the client registry or the entry functions through
-- _G.MapkoSkin.
local Shared = NS.PublicAPIShared
NS.PublicAPIShared = nil
local clients = Shared.clients
local GuardedCall = Shared.GuardedCall
local clientRecords = Shared.clientRecords
local scopeRecords = Shared.scopeRecords
local WeakSet = Shared.WeakSet
local CopyTable = Shared.CopyTable
local ReadOption = Shared.ReadOption
local VisualSpec = Shared.VisualSpec
local ButtonControl = Shared.ButtonControl
local RuntimeEnabled = Shared.RuntimeEnabled
local SafeTarget = Shared.SafeTarget
local ResolveIconSpec = Shared.ResolveIconSpec
local TargetEntry = Shared.TargetEntry
local ClaimDependency = Shared.ClaimDependency
local CleanupEntry = Shared.CleanupEntry
local DropEntry = Shared.DropEntry
local GetScope = Shared.GetScope
local ReconcileEntry = Shared.ReconcileEntry
local QueueEntry = Shared.QueueEntry
local SelectEntry = Shared.SelectEntry
local NextSettingsGeneration = Shared.NextSettingsGeneration
local HasMethod = NS.Safety.HasMethod
local ReadableMethod = NS.Safety.ReadableMethod

local listenerOwner = {}
local listenerActive = false

local ScopeMethods = {}
local ClientMethods = {}
local ActionOptions

local nineSlicePieces = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center",
}

local capabilities = {
    dropdowns = true, checkButtons = true, sliders = true, scrollBars = true,
    directionalWindowActions = true, captionActions = true, registeredWindows = true,
    targetStatus = true, targetNotifications = true, menuStyleTokens = true, registeredAddonSwitch = true,
    windowGeometry = true, menuDescriptionStyling = true, standardWidgetArtwork = true,
    windowFitBounds = true, menuDescriptionFontOptions = true, menuSurface = true,
    batches = true,
    menuMotion = true,
    labels = true,
    windowActions = true,
    appearanceSignal = true,
    combatCoalescing = true,
    cosmetics = true,
    defensiveThemeReads = true,
    icons = true,
    reversibleControls = true,
    surfaces = true,
}

local windowActionSetters = {
    "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture", "SetDisabledTexture",
}

local function ValidIdentifier(value)
    if type(value) ~= "string" or #value < 1 or #value > 64 then return false end
    if value:match("^%s") or value:match("%s$") then return false end
    return value:match("^[^:%c]+$") ~= nil
end

local function GetClient(facade)
    local record = clientRecords[facade]
    if not record or record.released or record.unregisterPending then
        return nil, "released"
    end
    return record
end

local function NewScope(client, key)
    local facade = setmetatable({}, { __index = ScopeMethods })
    local scope = {
        client = client,
        facade = facade,
        key = key,
        targets = WeakSet(),
        pendingKey = "public-scope:" .. key,
        releaseEpoch = 0,
        released = false,
    }
    scope.suspended = PublicAPI.playerReady and not RuntimeEnabled(scope)
    scopeRecords[facade] = scope
    return scope
end

local function QueueVisual(scope, target, entry, checked)
    if scope.batchDeferred then
        entry.status = "queued"
        if not entry.batchJob then
            entry.batchJob = function()
                if scope.targets[target] == entry and not scope.released and not scope.client.released
                    and not scope.client.unregisterPending then QueueEntry(scope, target, entry) end
            end
        end
        NS.Registry.QueueJob(entry.batchJob)
        return true, "queued"
    end
    return QueueEntry(scope, target, entry, checked)
end

local function RequestVisual(facade, target, aspect, value, needsRegions, checked)
    local scope, reason = GetScope(facade)
    if not scope then return false, reason end
    local entry
    entry, reason = TargetEntry(scope, target, needsRegions, checked)
    if not entry then return false, reason end
    if aspect == "surface" and entry.control then return false, "kind-conflict" end
    if aspect == "control" and entry.surface then return false, "kind-conflict" end
    if aspect == "control" and entry.control and entry.control.kind ~= value.kind
        and (entry.control.kind == "windowAction" or value.kind == "windowAction" or entry.control.widget or value.widget) then
        return false, "kind-conflict"
    end
    entry.release = nil
    entry.keepEpoch = scope.releaseEpoch
    if aspect == "window" then Shared.registeredWindows[entry], entry.skipClose = true, nil end
    local parent = entry.sponsor or entry.captionHost
    if aspect == "control" and parent then
        parent.ownedClose, parent.skipClose, entry.sponsor, entry.captionHost = nil, true, nil, nil
    end
    entry[aspect] = value
    return QueueVisual(scope, target, entry, checked)
end

-- MSUF registers its options controls while most are hidden: the option copy
-- waits for the paint (ReconcileNow), and the caller's target checks are not
-- repeated in this call. Every other client keeps the full path.
local function RequestSpec(facade, target, aspect, make, options)
    local scope = GetScope(facade)
    if scope and scope.client.name == "MidnightSimpleUnitFrames" then
        if NS.Safety.Public(target) and target ~= nil then
            local entry = scope.targets[target]
            local req = entry and entry[aspect]
            if req and req.make then
                req.make, req.options = make, options
                return RequestVisual(facade, target, aspect, req, true, true)
            end
            return RequestVisual(facade, target, aspect, { aspect = aspect, make = make, options = options }, true, true)
        end
        return RequestVisual(facade, target, aspect, make(facade, options), true)
    end
    return RequestVisual(facade, target, aspect, make(facade, options), true)
end

local function ContentOwner(scope, frame)
    local ownEntry = scope.targets[frame]
    for _ = 1, 16 do
        local entry = scope.targets[frame]
        if entry and entry.menu then return entry.owner end
        frame = NS.Safety.Read(frame, "GetParent")
        if not frame then break end
    end
    return ownEntry and ownEntry.owner or scope
end

-- An explicit completed-content signal; never observes typing or row reuse.
function ScopeMethods:AnimateContent(frame, token)
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    local safe
    safe, reason = SafeTarget(frame, true)
    if not safe then return false, reason end
    -- SafeTarget proved the frame readable and not forbidden, so read its
    -- members without asking IsForbidden twice more on every page switch.
    if not ReadableMethod(frame, "CreateAnimationGroup") or not ReadableMethod(frame, "HookScript") then
        return false, "unsupported-frame"
    end
    if not NS.Safety.Public(token) or token == nil then return false, "invalid-token" end
    local owner = ContentOwner(scope, frame)
    if token == false then PublicAPI.StopContent(owner, frame) return true end
    if not RuntimeEnabled(scope) or scope.suspended then return false, "inactive" end
    return PublicAPI.PlayContent(frame, owner, token)
end

-- A menu boundary and its native lists; no global frame discovery.
function ScopeMethods:RegisterMenu(frame, contentOnly)
    if not NS.Safety.Public(contentOnly) then return false, "invalid-options" end
    if not HasMethod(frame, "HookScript") or not HasMethod(frame, "GetObjectType") then
        return false, "unsupported-frame"
    end
    return RequestVisual(self, frame, "menu", contentOnly == true and "content" or true, true)
end

-- Style an explicitly supplied FontString. Its addon owns text and layout.
function ScopeMethods:SkinLabel(label)
    if not NS.LabelStyle.CanStyle(label) then
        return false, "unsupported-label"
    end
    return RequestVisual(self, label, "label", true, false)
end

-- SafeTarget proved each target readable and not forbidden, so the method
-- checks read members directly.
function ScopeMethods:SkinFrame(frame, options)
    local safe, reason = SafeTarget(frame, true)
    if not safe then return false, reason end
    if not ReadableMethod(frame, "CreateTexture") then return false, "unsupported-frame" end
    return RequestSpec(self, frame, "surface", VisualSpec, options)
end

function ScopeMethods:SkinButton(button, options)
    local safe, reason = SafeTarget(button, true)
    if not safe then return false, reason end
    if not ReadableMethod(button, "SetHighlightTexture")
        or not ReadableMethod(button, "SetPushedTexture") then
        return false, "unsupported-control"
    end
    return RequestSpec(self, button, "control", ButtonControl, options)
end

-- Explicit role for authored addon buttons; never guess from names or scripts.
function ScopeMethods:SkinWindowAction(button, kind, options)
    local safe, reason = SafeTarget(button, true)
    if not safe then return false, reason end
    if not NS.Safety.Public(kind) then return false, "invalid-action" end
    if kind ~= "close" and kind ~= "minimize" and kind ~= "maximize" and kind ~= "restore"
        and kind ~= "expand" and kind ~= "collapse" then return false, "invalid-action" end
    for index = 1, #windowActionSetters do
        if not HasMethod(button, windowActionSetters[index]) then return false, "unsupported-control" end
    end
    local style
    style, reason = ActionOptions(kind, options)
    if not style then return false, reason end
    local motion = ReadOption(options, "motion")
    if type(motion) ~= "boolean" then
        local scope = GetScope(self)
        motion = not (scope and scope.client.name == "MidnightSimpleUnitFrames")
    end
    return RequestVisual(self, button, "control", {
        kind = "windowAction", action = kind, motion = motion,
        caption = style.appearance == "caption", options = style,
    }, true)
end

function ScopeMethods:SkinThreeSliceButton(button, options)
    local safe, reason = SafeTarget(button, true)
    if not safe then return false, reason end
    if not HasMethod(button, "SetHighlightTexture")
        or not HasMethod(button, "SetPushedTexture") then
        return false, "unsupported-control"
    end
    return RequestVisual(self, button, "control", {
        kind = "threeSlice", spec = VisualSpec(self, options),
    }, true)
end

function ScopeMethods:SkinTab(tab, options)
    local safe, reason = SafeTarget(tab, true)
    if not safe then return false, reason end
    if not HasMethod(tab, "SetHighlightTexture")
        or not HasMethod(tab, "SetPushedTexture") then
        return false, "unsupported-control"
    end
    return RequestVisual(self, tab, "control", {
        kind = "tab", spec = VisualSpec(self, options),
    }, true)
end

function ScopeMethods:SkinSearchBox(searchBox, options)
    local safe, reason = SafeTarget(searchBox, true)
    if not safe then return false, reason end
    if not HasMethod(searchBox, "CreateTexture") then return false, "unsupported-control" end
    return RequestVisual(self, searchBox, "control", {
        kind = "searchBox", spec = VisualSpec(self, options),
    }, true)
end

function ScopeMethods:SkinIcon(button, options)
    local safe, reason = SafeTarget(button, true)
    if not safe then return false, reason end
    if not HasMethod(button, "CreateTexture") then return false, "unsupported-icon" end
    local spec
    spec, reason = ResolveIconSpec(button, options)
    if not spec then return false, reason end
    local scope
    scope, reason = GetScope(self)
    if not scope then return false, reason end
    local existing = scope.targets[button]
    local entry
    entry, reason = TargetEntry(scope, button, true)
    if not entry then return false, reason end
    local claimed
    claimed, reason = ClaimDependency(entry, spec.nativeBorder)
    if not claimed then
        if not existing then DropEntry(scope, button, entry) end
        return false, reason
    end
    entry.release = nil
    entry.keepEpoch = scope.releaseEpoch
    entry.icon = spec
    return QueueVisual(scope, button, entry)
end

function ScopeMethods:Fade(region)
    local safe, reason = SafeTarget(region, false)
    if not safe then return false, reason end
    if not HasMethod(region, "SetAlpha") or not HasMethod(region, "GetAlpha") then
        return false, "unsupported-region"
    end
    return RequestVisual(self, region, "cosmetic", "alpha", false)
end

function ScopeMethods:SuppressVertexAlpha(region)
    local safe, reason = SafeTarget(region, false)
    if not safe then return false, reason end
    if not HasMethod(region, "SetVertexColor") or not HasMethod(region, "GetVertexColor") then
        return false, "unsupported-region"
    end
    return RequestVisual(self, region, "cosmetic", "vertex", false)
end

function ScopeMethods:FadeNineSlice(nineSlice)
    if type(nineSlice) ~= "table" then return false, "invalid-target" end
    local result, reason = true, "applied"
    for index = 1, #nineSlicePieces do
        local region = ReadOption(nineSlice, nineSlicePieces[index])
        if region then
            local applied, detail = self:Fade(region)
            if not applied then result, reason = false, detail end
        end
    end
    return result, reason
end

-- Explicit bounded target lists for construction/acquire paths. Each target
-- uses the same coalesced queue and ownership checks as individual calls.
-- No callbacks, frame discovery or background traversal enter this API.
local batchMethods = {
    frame = "SkinFrame", button = "SkinButton", tab = "SkinTab", input = "SkinSearchBox",
    dropdown = "SkinDropdown", checkButton = "SkinCheckButton", slider = "SkinSlider", scrollBar = "SkinScrollBar",
    window = "RegisterWindow", windowAction = "SkinWindowAction", ["label"] = "SkinLabel", icon = "SkinIcon", menu = "RegisterMenu", fade = "Fade",
}
local MAX_BATCH_TARGETS = 256

function ScopeMethods:SkinBatch(items)
    local scope, scopeReason = GetScope(self)
    if not scope then return false, scopeReason, 0 end
    if not NS.Safety.Public(items) or type(items) ~= "table" or getmetatable(items) ~= nil then
        return false, "invalid-batch", 0
    end
    -- Validate the complete shape before accepting any new visual requests.
    local count = 0
    for key, item in pairs(items) do
        if not NS.Safety.Public(key) or type(key) ~= "number" or key % 1 ~= 0
            or key < 1 or key > MAX_BATCH_TARGETS then return false, "invalid-batch", 0 end
        if not NS.Safety.Public(item) or type(item) ~= "table" or getmetatable(item) ~= nil then
            return false, "invalid-entry", 0
        end
        local kind = rawget(item, "kind")
        if not NS.Safety.Public(kind) or not batchMethods[kind] then return false, "invalid-kind", 0 end
        count = count + 1
    end
    for index = 1, count do
        if rawget(items, index) == nil then return false, "sparse-batch", 0 end
    end
    for index = 1, count do
        local item = rawget(items, index)
        local method = batchMethods[rawget(item, "kind")]
        scope.batchDeferred = true
        local target, options = rawget(item, "target"), rawget(item, "options")
        local accepted, reason
        if method == "SkinWindowAction" then accepted, reason = GuardedCall(ScopeMethods[method], self, target, rawget(item, "action"), options)
        else accepted, reason = GuardedCall(ScopeMethods[method], self, target, options) end
        scope.batchDeferred = nil
        if not accepted then return false, reason, index - 1 end
    end
    return true, "queued", count
end

function ScopeMethods:SetActive(target, active)
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    local entry = scope.targets[target]
    if not entry or (not entry.surface and not entry.control) then
        return false, "unknown-target"
    end
    entry.release = nil
    entry.keepEpoch = scope.releaseEpoch
    entry.active = active == true
    return SelectEntry(scope, target, entry)
end

function ScopeMethods:SetVisible(target, visible)
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    local entry = scope.targets[target]
    if not entry or (not entry.surface and not entry.control) then
        return false, "unknown-target"
    end
    entry.release = nil
    entry.keepEpoch = scope.releaseEpoch
    entry.visible = visible == true
    return QueueEntry(scope, target, entry)
end

function ScopeMethods:Refresh(target)
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    local entry = scope.targets[target]
    if not entry then return false, "unknown-target" end
    entry.release = nil
    entry.keepEpoch = scope.releaseEpoch
    return QueueEntry(scope, target, entry)
end

function ScopeMethods:Release(target)
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    local content = PublicAPI.StopContent(ContentOwner(scope, target), target)
    local entry = scope.targets[target]
    if not entry then return content, content and "released" or "unknown-target" end
    local parent = entry.sponsor or entry.captionHost
    if parent then parent.skipClose = true end
    entry.release = true
    entry.keepEpoch = nil
    return QueueEntry(scope, target, entry)
end

local function RunScopeOperation(scope)
    local operation = scope.pendingOperation
    if operation == "release" then PublicAPI.StopContent(scope) end
    local epoch = scope.pendingEpoch
    scope.pendingOperation = nil
    scope.pendingEpoch = nil
    local targets = {}
    for target in pairs(scope.targets) do targets[#targets + 1] = target end
    local success, reason = true, operation == "release" and "released" or "applied"
    for index = 1, #targets do
        local target = targets[index]
        local entry = scope.targets[target]
        if entry then
            if operation == "release" and entry.keepEpoch ~= epoch then entry.release = true end
            local applied, detail = ReconcileEntry(scope, target, entry)
            if not applied then success, reason = false, detail end
        end
    end
    return success, reason
end

local function QueueScopeOperation(scope, operation)
    if operation == "release" then
        scope.releaseEpoch = scope.releaseEpoch + 1
        scope.pendingEpoch = scope.releaseEpoch
    end
    scope.pendingOperation = operation
    if not PublicAPI.playerReady then return true, "pending" end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(scope.pendingKey, function()
            RunScopeOperation(scope)
        end)
        return true, "deferred"
    end
    local applied, reason = RunScopeOperation(scope)
    return applied == true, reason
end

function ScopeMethods:RefreshAll()
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    return QueueScopeOperation(scope, "refresh")
end

ScopeMethods.IsCurrent = Shared.ScopeIsCurrent

function ScopeMethods:ReleaseAll()
    local scope, reason = GetScope(self)
    if not scope then return false, reason end
    return QueueScopeOperation(scope, "release")
end

function ScopeMethods:GetColor(token)
    return NS.Theme.GetColor(token)
end

function ScopeMethods:GetFont()
    return NS.Typography.GetSelectionPath(NS.Typography.GetSelection())
end

function ScopeMethods:GetLook()
    return NS.DB and NS.DB.theme and NS.DB.theme.look or "midnight"
end

function ScopeMethods:HasTranslucentShell()
    return NS.Surface.UsesGlassCompositing()
end

function ScopeMethods:GetAppearance(key)
    local value = NS.DB and NS.DB.theme and NS.DB.theme[key]
    return type(value) ~= "table" and value or nil
end

function ScopeMethods:IsEnabled()
    local scope = GetScope(self)
    return scope ~= nil and RuntimeEnabled(scope) == true
end

function ScopeMethods:IsReady()
    return PublicAPI.playerReady == true
end

local function SuspendScopeNow(scope)
    scope.suspended = true
    PublicAPI.StopContent(scope)
    for _, entry in pairs(scope.targets) do
        local ok, reason = CleanupEntry(entry)
        entry.status, entry.failure = ok and "suspended" or "failed", reason
    end
end

local function ResumeScopeNow(scope)
    scope.suspended = false
    local targets = {}
    for target in pairs(scope.targets) do targets[#targets + 1] = target end
    for index = 1, #targets do
        local target = targets[index]
        local entry = scope.targets[target]
        if entry then ReconcileEntry(scope, target, entry) end
    end
end

local function UnregisterClientNow(record)
    record.mainScope.pendingOperation = "release"
    local released, reason = RunScopeOperation(record.mainScope)
    if not released then
        -- Keep the client reachable when a target became unsafe after it was
        -- accepted.  Dropping the owner here would strand native state that
        -- could not be restored fail-closed; the caller can retry once safe.
        record.unregisterPending = false
        return false, reason
    end
    record.mainScope.released = true
    record.released = true
    record.unregisterPending = false
    clients[record.name] = nil
    if record.cooperative then NS.Safety.Dispatch(PublicAPI.OnRegistrationChanged, record.name, false) end
    NS.CombatGate.Cancel(record.mainScope.pendingKey)
    return true, "unregistered"
end

function ClientMethods:GetName()
    local record = clientRecords[self]
    return record and record.name or nil
end

function ClientMethods:Unregister()
    local record, reason = GetClient(self)
    if not record then return false, reason end
    record.unregisterPending = true
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("public-client:" .. record.name, function()
            UnregisterClientNow(record)
        end)
        return true, "deferred"
    end
    local unregistered, detail = UnregisterClientNow(record)
    return unregistered == true, detail
end

ActionOptions = NS.InstallPublicControls(ScopeMethods, GetScope, SafeTarget, RequestVisual, RuntimeEnabled)
NS.InstallPublicControls = nil
for name, method in pairs(ScopeMethods) do ClientMethods[name] = method end

local function NewClient(name, options, internal)
    local facade = setmetatable({}, { __index = ClientMethods })
    local record = {
        facade = facade,
        internal = internal or name == "MidnightSimpleUnitFrames",
        integrationVersion = math.floor(NS.Clamp(
            ReadOption(options, "integrationVersion"), 1, 2147483647)),
        name = name,
    }
    record.mainScope = NewScope(record, name .. ":main")
    clientRecords[facade] = record
    scopeRecords[facade] = record.mainScope
    clients[name] = record
    return record
end

local function RegisterAddon(name, options, internal)
    if not ValidIdentifier(name) then return nil, "invalid-addon" end
    if options ~= nil and type(options) ~= "table" then return nil, "invalid-options" end
    if clients[name] and not clients[name].released then return nil, "already-registered" end
    local record = NewClient(name, options, internal)
    record.cooperative = Shared.ScopeAllowed(record.mainScope)
    if record.cooperative then NS.Safety.Dispatch(PublicAPI.OnRegistrationChanged, name, true) end
    return record.facade, PublicAPI.playerReady and "registered" or "pending"
end

function API:RegisterAddon(name, options)
    if self ~= API then options, name = name, self end
    return RegisterAddon(name, options)
end

function PublicAPI.RegisterSuiteAddon(moduleID)
    return RegisterAddon("MSUF_Suite_" .. moduleID, nil, true)
end

function API:GetRegisteredAddons()
    local result = {}
    for name, record in pairs(clients) do
        if not record.released then
            result[#result + 1] = {
                name = name,
                integrationVersion = record.integrationVersion,
            }
        end
    end
    table.sort(result, function(left, right) return left.name < right.name end)
    return result
end

function API:GetCapabilities()
    return CopyTable(capabilities)
end

function API:HasCapability(name)
    return capabilities[name] == true
end

function API:GetVersion()
    return NS.version, PublicAPI.major, PublicAPI.minor
end

function API:IsReady()
    return PublicAPI.playerReady == true
end

function API:IsEnabled()
    return RuntimeEnabled()
end

function API:GetColor(token)
    return NS.Theme.GetColor(token)
end

function API:GetFont()
    return ScopeMethods.GetFont(API)
end

function API:GetLook()
    return NS.DB and NS.DB.theme and NS.DB.theme.look or "midnight"
end

function API:GetAppearance(key)
    local value = NS.DB and NS.DB.theme and NS.DB.theme[key]
    return type(value) ~= "table" and value or nil
end

function API:GetAppearanceSnapshot()
    local theme = NS.DB and NS.DB.theme or {}
    local geometry = NS.DB and NS.DB.geometry or {}
    return {
        menuAnimations = theme.menuAnimations,
        reduceMotion = theme.reduceMotion,
        readableValues = theme.readableValues,
        smoothScrolling = theme.smoothScrolling,
        gradient = theme.gradient,
        gradientDirection = theme.gradientDirection,
        gradientStrength = theme.gradientStrength,
        shellOpacity = theme.shellOpacity,
        panelOpacity = theme.panelOpacity,
        controlOpacity = theme.controlOpacity,
        borderOpacity = theme.borderOpacity,
        materialDepth = theme.materialDepth,
        hoverStyle = theme.hoverStyle,
        hoverIntensity = theme.hoverIntensity,
        iconBorderStyle = theme.iconBorderStyle,
        windowActionStyle = (NS.DB and NS.DB.icons and NS.DB.icons.windowActions or NS.Defaults.icons.windowActions).style,
        geometry = {
            family = geometry.family,
            radius = geometry.radius,
            border = geometry.border,
            controlShape = geometry.controlShape,
        },
    }
end

-- Read-only lifecycle signal for cooperative renderers. No caller callback is
-- accepted or retained. Consumers may secure-post-hook this method; they must
-- not replace it. Signals run after reconciliation and never from a hot path.
function API:OnAppearanceChanged() end

local function SyncClientNow(record)
    if record.released or record.unregisterPending then return end
    local scope = record.mainScope
    local cooperative = Shared.ScopeAllowed(scope)
    if cooperative and not record.cooperative then NS.Safety.Dispatch(PublicAPI.OnRegistrationChanged, record.name, true) end
    if scope.pendingOperation then
        scope.suspended = not RuntimeEnabled(scope)
        RunScopeOperation(scope)
    elseif RuntimeEnabled(scope) then ResumeScopeNow(scope)
    else SuspendScopeNow(scope) end
    if not cooperative and record.cooperative then NS.Safety.Dispatch(PublicAPI.OnRegistrationChanged, record.name, false) end
    record.cooperative = cooperative
end

local function QueueClientSync(record)
    if not NS.IsCombatLocked() then
        SyncClientNow(record)
        return true
    end
    return NS.CombatGate.RunOrDefer("public-client-sync:" .. record.name, function()
        SyncClientNow(record)
    end)
end

-- Settings notifications arrive once per slider tick or colour-picker move,
-- and consumers repaint whole menus and modules on the signal: it goes out
-- once per frame for each distinct domain and key, after that frame's
-- writes, each signal its own error boundary.
local queuedSignals, queuedSignalKeys = {}, {}

local function EmitAppearanceSignals()
    local signals = queuedSignals
    queuedSignals, queuedSignalKeys = {}, {}
    for index = 1, #signals do
        local signal = signals[index]
        NS.Safety.Dispatch(API.OnAppearanceChanged, API, signal[1], signal[2])
    end
end

local function QueueAppearanceSignal(domain, key)
    local id = tostring(domain) .. "\31" .. tostring(key)
    if queuedSignalKeys[id] then return end
    queuedSignalKeys[id] = true
    queuedSignals[#queuedSignals + 1] = { domain, key }
    NS.Registry.QueueJob(EmitAppearanceSignals)
end

local function OnRegistryChanged(_, domain, key)
    -- First, so the client syncs below record the new settings.
    NextSettingsGeneration()
    if domain == "profile" or domain == "adapter" and (key == "master" or key == "blizzardWindowsEnabled") then
        for _, record in pairs(clients) do NS.Safety.Dispatch(QueueClientSync, record) end
    elseif (domain == "addonSkins" and key == "registered") or (domain == "theme" and key == "reset") then
        for _, record in pairs(clients) do
            local scope = record.mainScope
            -- A factory reset can change the master switch without changing registration.
            if record.cooperative ~= Shared.ScopeAllowed(scope) or (domain == "theme" and scope.suspended == RuntimeEnabled(scope)) then
                NS.Safety.Dispatch(QueueClientSync, record)
            end
        end
    elseif domain == "windowControls" then
        for entry in pairs(Shared.registeredWindows) do QueueEntry(entry.scope, entry.target, entry) end
    end
    if domain == "typography" then
        for _, scope in pairs(scopeRecords) do
            for target, entry in pairs(scope.targets) do
                if entry.label then QueueEntry(scope, target, entry) end
            end
        end
    end
    QueueAppearanceSignal(domain, key)
end

function PublicAPI.Activate()
    if listenerActive then return end
    listenerActive = true
    NS.Registry.AddListener(listenerOwner, OnRegistryChanged)
end

function PublicAPI.OnDatabaseReady()
    PublicAPI.databaseReady = true
end

function PublicAPI.OnPlayerLogin()
    PublicAPI.databaseReady = true
    PublicAPI.playerReady = true
    for _, record in pairs(clients) do NS.Safety.Dispatch(QueueClientSync, record) end
    NS.Safety.Dispatch(API.OnAppearanceChanged, API, "ready")
end

local function RefreshAllNow()
    local success, reason = true, "applied"
    for _, record in pairs(clients) do
        record.mainScope.suspended = not RuntimeEnabled(record.mainScope)
        local applied, detail = GuardedCall(QueueScopeOperation, record.mainScope, "refresh")
        if not applied then success, reason = false, detail end
    end
    return success, reason
end

function PublicAPI.RefreshAll()
    if not PublicAPI.playerReady then return false, "pending" end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("public:refresh-all", RefreshAllNow)
        return true, "deferred"
    end
    return RefreshAllNow()
end

return PublicAPI
