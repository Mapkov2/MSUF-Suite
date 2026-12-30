local _, P = ...
local NS, S = P.NS, P.Suite
-- Suite frames join MSUF Edit Mode through its public API (identical in the
-- Main and Classic MSUF builds). Each element moves a frame the suite owns;
-- positions are ordinary module settings, so undo, discard and profiles work
-- through the normal Set/SetMany path.
local owners, sessionAPI = {}, nil
local profile, epoch, layouts = nil, 0, {}
local EMPTY = {}
local SIZE_LABELS = { width = "Width", height = "Height", scale = "Scale %", panelScale = "Scale %",
    minHeight = "Minimum height" }

-- Captured states belong to one profile. A profile switch invalidates them.
local function Epoch()
    if profile ~= NS.DB then
        profile = NS.DB
        epoch = epoch + 1
    end
    return epoch
end

-- A module that rewrote the positions under its captured states (the cooldown
-- manager's layout per specialization) retires those: their undo or discard
-- would write the other layout back. Every other module's states stay valid.
function S.InvalidateEditStates(id)
    layouts[id] = (layouts[id] or 0) + 1
end

local Finite = S.Finite

local function API()
    local api = _G.MSUF_EditModeAPI
    if type(api) == "table" and type(api.RegisterElement) == "function" then return api end
end

local function OwnerName(id)
    return "MSUFSuite." .. id
end

function S.SuppressHostElement(owner, key, claim)
    NS.HostBridge.SuppressEditElement(owner, key, claim)
end

local function SessionChanged(active)
    local bridge = active and NS.HostBridge
    if bridge then bridge.RefreshSuppressedEditElements() end
    S.SetEditMode(active)
end

-- The any-edit-mode listener covers MSUF's own preview, including suspension
-- by another edit mode. It has no removal API; the closure is inert once no
-- suite module is active.
local anyListener = false
local function EnsureSession(api)
    if not anyListener and type(_G.MSUF_RegisterAnyEditModeListener) == "function" then
        anyListener = true
        _G.MSUF_RegisterAnyEditModeListener(function(active) SessionChanged(active == true) end)
    elseif not anyListener and sessionAPI ~= api and type(api.RegisterSessionListener) == "function" then
        api.RegisterSessionListener("MSUFSuite", SessionChanged)
        sessionAPI = api
    end
    -- Joining an existing session only synchronizes the mover. Claims refresh
    -- when made and on session entry, not again for each registered element.
    if api.IsActive and api.IsActive() then S.SetEditMode(true) end
end

-- Ordinary movers also work when the host only provides the basic Edit Mode API.
local function FrameAnchors()
    local bridge = NS.HostBridge
    return bridge and bridge.FrameAnchors and bridge.FrameAnchors()
end

-- Positions are offsets against the same point of the screen or the
-- selected marker, in the frame's own scale. Never reparent the host.
function S.MoverParent(frame, target, point)
    if not target or target == "" then
        if not frame.suiteAnchorParent then return UIParent end
        target = nil
    end
    local registry = FrameAnchors()
    if not registry then return UIParent end
    local parent = registry.AnchorParent(frame, target, point)
    frame.suiteAnchorParent = target and parent or nil
    return parent
end

local function Place(frame, point, x, y, parent)
    frame:ClearAllPoints()
    frame:SetPoint(point, parent or UIParent, point, x, y)
end

local function Setting(id, key)
    return S.Config(id)[key]
end

local function FrameControl(id, spec)
    local key = spec.anchorKey
    local row = { id = key, label = S.Text("Attach to"), kind = "choice" }
    local dock = S.catalog[id].rules.anchorTarget
    NS.HostBridge.FrameAnchorSetting(row, id, key, spec.elementKey, Setting, S.Set, S.SetMany, dock and dock.choices[2])
    return row
end

local function ValidState(state)
    return type(state) == "table" and state.epoch == Epoch() and not NS.IsCombatLocked()
        and type(state.values) == "table"
end

-- Owner controls edit profile coordinates on every supported host. The axis
-- metadata replaces newer hosts' generic screen-position row. A
-- native bag window starts at Blizzard's live position until first moved.
local function PositionValues(id, spec)
    local config = S.Config(id)
    local values = { [spec.xKey] = config[spec.xKey], [spec.yKey] = config[spec.yKey] }
    if spec.capture then spec.capture(values) end
    return values
end

local function SetPositionValue(id, spec, key, value)
    if spec.offsetKeys then
        local x, y = spec.offsetKeys()
        if x then return S.Set(id, key == spec.xKey and x or y, value) end
    end
    if not spec.moveValues then return S.Set(id, key, value) end
    local values = PositionValues(id, spec)
    values[key] = value
    for flag, enabled in pairs(spec.moveValues) do values[flag] = enabled end
    return S.SetMany(id, values)
end

local function PopupControls(id, spec)
    if spec.quickPosition == false then return spec.extraControls end
    local controls, rules = {}, S.catalog[id].rules
    local api = API()
    local capabilities = api and api.GetCapabilities and api.GetCapabilities()
    -- The screen row is the default on hosts with relative position steps.
    -- Retain existing opt-ins and owner offsets on older hosts.
    local screenPosition = capabilities and capabilities.positionFields
        and (spec.screenPosition == true or capabilities.relativePositionSteps and spec.screenPosition ~= false)
    local axes = screenPosition and EMPTY or { { spec.xKey, "X" }, { spec.yKey, "Y" } }
    for _, axis in ipairs(axes) do
        local key, label = axis[1], axis[2]
        local rule = rules[key]
        if rule and rule.min and rule.max then
            controls[#controls + 1] = {
                id = key, label = label, kind = "number", min = rule.min, max = rule.max, step = 1,
                positionAxis = key == spec.xKey and "x" or "y",
                get = function() return PositionValues(id, spec)[key] end,
                set = function(value) return SetPositionValue(id, spec, key, value) end,
            }
        end
    end
    if spec.anchorKey and capabilities and capabilities.choiceControls then controls[#controls + 1] = FrameControl(id, spec) end
    for _, control in ipairs(spec.extraControls or EMPTY) do controls[#controls + 1] = control end
    -- Numeric sizing uses the existing external popup API; that API has no drag-resize contract.
    for _, key in ipairs(spec.sizeKeys or EMPTY) do
        local label = SIZE_LABELS[key]
        local rule, exists = rules[key], false
        for _, control in ipairs(controls) do
            if control.id == key then
                exists = true
                break
            end
        end
        if not exists and rule and rule.min and rule.max then
            controls[#controls + 1] = { id = key, label = S.Text(label or rule.label or key), kind = "number",
                min = rule.min, max = rule.max, step = rule.step or 1,
                get = function() return S.Config(id)[key] end,
                set = function(value) return S.Set(id, key, value) end }
        end
    end
    return controls
end

local function CaptureKeys(spec)
    local keys, seen = {}, {}
    for _, list in ipairs({spec.historyKeys or EMPTY, spec.sizeKeys or EMPTY}) do
        for _, key in ipairs(list) do
            if not seen[key] then
                keys[#keys+1]=key
                seen[key]=true
            end
        end
    end
    return keys
end

local function ResetPosition(id, spec)
    local rules = S.catalog[id].rules
    if spec.offsetKeys then
        local x, y = spec.offsetKeys()
        if x then return S.SetMany(id, { [x] = rules[x].default, [y] = rules[y].default }) end
    end
    local values = { [spec.xKey] = rules[spec.xKey].default, [spec.yKey] = rules[spec.yKey].default }
    if spec.pointKey then values[spec.pointKey] = rules[spec.pointKey].default end
    if spec.anchorKey then values[spec.anchorKey] = "" end
    for _, key in ipairs(spec.resetKeys or EMPTY) do values[key] = rules[key].default end
    if spec.placeDefault then
        local config = S.Config(id)
        values[spec.xKey], values[spec.yKey] = spec.placeDefault(config, spec.xKey), spec.placeDefault(config, spec.yKey)
    end
    return S.SetMany(id, values)
end

-- The element's frame (spec.getFrame) while it is accessible, its scale
-- and the anchor point its x/y offsets use.
local function SpecFrame(spec)
    local frame = spec.getFrame()
    if frame and not NS.Safety.IsForbidden(frame) then return frame end
end

local function SpecScale(spec)
    local frame = SpecFrame(spec)
    local scale = frame and frame:GetScale()
    return Finite(scale) and scale > 0 and scale or 1
end

local function SpecPoint(spec)
    return type(spec.point) == "function" and spec.point() or spec.point or "CENTER"
end

-- The saved values an undo restores (position and captureKeys).
local function CaptureState(id, spec, captureKeys)
    local config = S.Config(id)
    local values = { [spec.xKey] = config[spec.xKey], [spec.yKey] = config[spec.yKey] }
    if spec.pointKey then values[spec.pointKey] = config[spec.pointKey] end
    if spec.anchorKey then values[spec.anchorKey] = config[spec.anchorKey] or "" end
    for _, key in ipairs(captureKeys) do values[key] = config[key] end
    local state = { epoch = Epoch(), layout = layouts[id], values = values }
    -- A module may start a drag from its live position (Bags: Blizzard's
    -- anchor while the bag never moved). Undo still restores the saved
    -- values, so a native anchor never reaches the profile.
    if spec.capture then
        local origin = { [spec.xKey] = values[spec.xKey], [spec.yKey] = values[spec.yKey] }
        spec.capture(origin)
        state.origin = origin
    end
    return state
end

-- A drag preview moves the frame; the commit writes the settings.
local function MovePosition(id, spec, request)
    local state = request and request.state
    if not ValidState(state) or state.layout ~= layouts[id] then return false end
    local scale = SpecScale(spec)
    local origin = state.origin or state.values
    local x = origin[spec.xKey] + (request.deltaX or 0) / scale
    local y = origin[spec.yKey] + (request.deltaY or 0) / scale
    if not Finite(x) or not Finite(y) then return false end
    if spec.move then
        local moved = spec.move(x, y, request)
        if moved ~= nil then return moved end
    end
    if request.phase ~= "commit" then
        -- Elements whose x/y are not UIParent offsets place themselves.
        if spec.place then return spec.place(x, y) == true end
        local frame = SpecFrame(spec)
        if not frame then return false end
        local point, parent = SpecPoint(spec)
        if spec.anchorKey then
            local target = state.values.anchorTarget ~= 2 and state.values[spec.anchorKey]
            parent = S.MoverParent(frame, target, point)
        end
        Place(frame, point, x, y, parent)
        if spec.onPreviewMove then spec.onPreviewMove() end
        return true
    end
    local values = {
        [spec.xKey] = spec.precisePosition and x or math.floor(x * 10 + 0.5) / 10,
        [spec.yKey] = spec.precisePosition and y or math.floor(y * 10 + 0.5) / 10,
    }
    for key, value in pairs(spec.moveValues or EMPTY) do values[key] = value end
    -- MSUF Edit Mode also commits a drag still held when combat starts.
    return S.CommitEditPosition(id, values)
end

-- Sidebar titles of the Suite pages (MSUF_Suite_Options/Menu/PageDeclarations.lua labels), by page key.
local PAGE_TITLES = {
    suite_actionbars = "Action Bars", suite_bags = "Bags", suite_buffReminders = "Buff Reminders", suite_chat = "Chat",
    suite_cooldownManager = "Cooldown Manager", suite_damageMeter = "Damage Meter", suite_dataTexts = "Data Bars",
    suite_devMode = "Dev Mode", suite_hud = "HUD", suite_minimap = "Minimap",
    suite_nameplates = "Nameplates", suite_qualityOfLife = "Quality of Life", suite_skin = "Skinning", suite_tooltips = "Tooltips",
}

local function PrepareAnchor(id, elementID, spec, element)
    local key = spec.xKey
    if not key then return end
    local anchor = key == "x" and "frameAnchor" or key:sub(1, -2) .. "FrameAnchor"
    local attachable = S.catalog[id].rules[anchor]
    if not (attachable or spec.anchorTarget) or not FrameAnchors() then return end
    if attachable then spec.anchorKey, spec.screenPosition = anchor, false end
    spec.elementKey = "external:" .. OwnerName(id):lower() .. ":" .. elementID:lower()
    element.getAnchorFrame = function()
        if not S.states[id].active or (spec.visible and not spec.visible()) then return end
        if spec.isEnabled and not spec.isEnabled() then return end
        if spec.readAnchor then return spec.readAnchor() end
        return SpecFrame(spec)
    end
end

local function Element(id, elementID, spec)
    local function Frame() return SpecFrame(spec) end
    local positionLock = spec.isPositionLocked
    local api = positionLock and API()
    local capabilities = api and api.GetCapabilities and api.GetCapabilities()
    local supportsPositionLock = capabilities and capabilities.positionLock == true
    local element = {
        id = elementID,
        label = S.Text(spec.label),
        group = "MSUF Suite",
        centerPopup = spec.centerPopup == true,
        -- A size the popup shows is one of its fields; the host's read-only W/H line never shows.
        sizeSummary = false,
        order = spec.order or 1000,
        getFrame = Frame,
        peekFrame = function()
            if S.states[id].active then return SpecFrame(spec) end
        end,
        isEnabled = function()
            return S.states[id].active and (not spec.isEnabled or spec.isEnabled())
                and (supportsPositionLock or not positionLock or not positionLock())
                and (not spec.visible or spec.visible()) and Frame() ~= nil
        end,
    }
    PrepareAnchor(id, elementID, spec, element)
    if spec.openSettings ~= false then
        element.openSettings = spec.openSettings or function() return S.Open(id) end
    end
    -- The host's captions name the module's page (the one openSettings opens); over its 120 bytes the host keeps its own.
    local title = spec.openSettings ~= false and PAGE_TITLES[S.catalog[id].page or "suite_" .. id]
    local caption = title and S.Text("Open %s settings"):format(S.Text(title))
    if caption and #caption <= 120 then element.settingsLabel = caption end
    if supportsPositionLock then element.isPositionLocked = positionLock end
    -- An older host refuses no unknown field but is not handed this one (it shows "Set in MSUF Suite").
    local reason = supportsPositionLock and title and capabilities.positionLockReason == true and S.Text("Set in %s ›"):format(S.Text(title))
    if reason and #reason <= 120 then element.positionLockReason = reason end
    if spec.nativePosition then
        element.captureState = spec.nativePosition.capture
        element.restoreState = spec.nativePosition.restore
        element.movePosition = spec.nativePosition.move
        element.resetPosition = spec.nativePosition.reset
        element.onSessionChanged = spec.nativePosition.onSessionChanged
        local api = API()
        local capabilities = api and api.GetCapabilities and api.GetCapabilities()
        if not (capabilities and capabilities.positionFields) then element.extraControls = spec.extraControls end
        return element
    end
    local captureKeys = CaptureKeys(spec)
    element.captureState = function() return CaptureState(id, spec, captureKeys) end
    element.restoreState = function(state)
        if not ValidState(state) then return false end
        -- The layout swapped since: MSUF's history restores the module's settings itself, and
        -- a refusal here would veto the undo of every element.
        if state.layout ~= layouts[id] then return true end
        return S.CommitEditPosition(id, state.values)
    end
    element.movePosition = function(request) return MovePosition(id, spec, request) end
    element.resetPosition = function() return ResetPosition(id, spec) end
    element.extraControls = PopupControls(id, spec)
    return element
end

-- spec: label, getFrame(), xKey, yKey, point (string or function), pointKey,
-- isEnabled(), visible(), order, quickPosition=false for owner-defined controls,
-- screenPosition overrides the screen row default for a specific mover,
-- precisePosition=true preserves subpixel anchor offsets across scaled one-pixel steps; extraControls, historyKeys,
-- sizeKeys (explicit catalog dimensions for this element), moveValues, resetKeys,
-- place(x, y) (drag preview for x/y that are not UIParent offsets),
-- onPreviewMove() updates dependent surfaces after standard placement,
-- move(x, y, request) handles a compound move or returns nil for the normal path,
-- capture(origin) (live drag start x/y; undo keeps the saved values),
-- offsetKeys() (optional attached axes for the numeric controls and reset),
-- openSettings routes to a page, or false for a mover without one.
-- Native owners supply nativePosition = { capture, restore, move } instead
-- of profile keys and can provide their own extraControls.
-- Returns true when MSUF Edit Mode accepted the element.
function S.RegisterOwnedMover(id, elementID, spec)
    local api = API()
    if not api or not S.catalog[id] then return false end
    owners[id] = owners[id] or {}
    if owners[id][elementID] then return true end
    local element = Element(id, elementID, spec)
    -- The host refuses a whole element when one control label is over 40 bytes, which a translation can be.
    for _, control in ipairs(element.extraControls or EMPTY) do
        local label, cut = control.label, 40
        if type(label) == "string" and #label > cut then
            -- Never split a UTF-8 sequence: step back while the next byte continues a character.
            while cut > 0 and label:byte(cut + 1) >= 128 and label:byte(cut + 1) < 192 do cut = cut - 1 end
            control.label = label:sub(1, cut)
        end
    end
    local ok = api.RegisterElement(OwnerName(id), element) == true
    if ok then
        owners[id][elementID] = spec
        EnsureSession(api)
    end
    return ok
end

-- Whether MSUF Edit Mode moves both elements of a module together (a Shift-click group).
function S.MoversGrouped(id, first, second)
    return NS.HostBridge.EditElementsGrouped(OwnerName(id), first, second)
end

function S.HasOwnedMover(id, elementID)
    return owners[id] ~= nil and owners[id][elementID] ~= nil
end

-- Both axes the mover of a position setting starts from, or nil without a registered one.
function S.MoverPosition(id, key)
    for _, spec in pairs(owners[id] or EMPTY) do
        if spec.xKey == key or spec.yKey == key then return PositionValues(id, spec) end
    end
end

function S.RefreshOwnedMovers(id)
    local api = API()
    if api and owners[id] and api.RefreshOwner then api.RefreshOwner(OwnerName(id)) end
end

function S.RefreshMoverAnchors(id, release)
    if not owners[id] then return end
    local registry = FrameAnchors()
    if not registry or not registry.HasAnchors() then return end
    local config = not release and S.Config(id)
    for _, spec in pairs(owners[id]) do
        if spec.elementKey then
            if spec.anchorKey and (release or (config[spec.anchorKey] or "") == ""
                or spec.visible and not spec.visible() or spec.isEnabled and not spec.isEnabled()) then
                local frame = (spec.readAnchor or spec.getFrame)()
                if frame and frame.suiteAnchorParent then S.MoverParent(frame) end
            end
            if not release then registry.RefreshAnchor(spec.elementKey) end
        end
    end
end

function S.UnregisterEditElements(id)
    S.RefreshMoverAnchors(id, true)
    local api = API()
    if owners[id] and api and api.UnregisterOwner then api.UnregisterOwner(OwnerName(id)) end
    owners[id] = nil
    if not next(owners) and sessionAPI then
        if sessionAPI.UnregisterSessionListener then sessionAPI.UnregisterSessionListener("MSUFSuite") end
        sessionAPI = nil
    end
end

-- Opens MSUF Edit Mode, preferably with the given element selected.
function S.OpenEditMode(id, elementID, strict, showPopup)
    if NS.IsCombatLocked() then return false end
    -- A refresh outside Edit Mode registers no new mover (Suite.lua ApplyModule).
    if id and S.states[id] and S.states[id].active then S.RefreshEditMover(id) end
    local api = API()
    if api and id and owners[id] and api.EnterEditMode then
        local owner = OwnerName(id)
        if elementID and owners[id][elementID] and api.EnterEditMode(owner, elementID) then
            if showPopup and api.OpenPopup then api.OpenPopup(owner, elementID) end
            return true
        end
        if strict then return false end
        for owned in pairs(owners[id]) do
            if api.EnterEditMode(owner, owned) then return true end
        end
    end
    if strict then return false end
    local em = _G.MSUF_EM2
    if em and em.State and type(em.State.Enter) == "function" then
        em.State.Enter("player")
        return true
    end
    return false
end

-- Edit Mode previews are cold transitions: modules re-apply so hidden or
-- faded surfaces become visible for placement outside combat.
function S.SetEditMode(active)
    active = active == true
    if S.editMode == active then return end
    S.editMode = active
    -- Movers a refresh created outside Edit Mode register now; the loop below re-applies their module.
    if active then
        for id, state in pairs(S.states) do
            if state.active then S.RefreshEditMover(id) end
        end
    end
    for id in pairs(owners) do
        local state = S.states[id]
        if state.active and state.editMode ~= active then
            local instance = S.instances and S.instances[id]
            -- Own sample frames can hide immediately even when Apply must wait for combat.
            if not active and instance and instance.HideEditPreview then S.Dispatch(instance.HideEditPreview, instance) end
            if instance and instance.OnEditModeChanged then
                if NS.IsCombatLocked() then
                    S.Queue(id)
                else
                    local completed, applied = NS.Dispatch(NS.Finish, instance.OnEditModeChanged, instance, active)
                    if completed and applied ~= false then
                        state.editMode = active
                    end
                end
            else
                S.Apply(id)
            end
        end
    end
end

-- A settings refresh can replace or disable a target outside Edit Mode.
-- Only starts, Edit Mode and explicit opens register any new movers.
function S.RefreshEditMover(id, refresh)
    local instance = S.instances[id]
    if not instance.RegisterMovers then return end
    if refresh then
        S.RefreshMoverAnchors(id)
        if not S.editMode then return end
    end
    instance:RegisterMovers()
    local api = not (anyListener or sessionAPI) and API()
    if api then EnsureSession(api) end
end
