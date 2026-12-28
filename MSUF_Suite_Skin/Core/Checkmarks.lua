local _, NS = ...

-- Recolor only verified Blizzard checkbox, menu-selection, dropdown-stepper
-- and close-button assets, and replace the exact Settings category highlight
-- with owned button states. Blizzard uses the same fields for unrelated
-- semantic art, so blanket texture passes remain unsafe. Ownership is
-- external, weak and reversible. Dropdown popups, the Settings panel and
-- legacy dropdown lists are tracked in CheckmarksMenus.lua.
local Checkmarks = {
    states = setmetatable({}, { __mode = "k" }),
    buttons = setmetatable({}, { __mode = "k" }),
    buttonOwners = setmetatable({}, { __mode = "k" }),
    dropdowns = setmetatable({}, { __mode = "k" }),
    settingsCategoryLists = setmetatable({}, { __mode = "k" }),
    owners = {},
    count = 0,
    legacyRegistered = false,
}
NS.Checkmarks = Checkmarks

local Safety = NS.Safety
local type = type
local isSecretValue = issecretvalue

local acceptedAtlases = {
    ["checkmark-minimal"] = "checkmark", ["checkmark-minimal-disabled"] = "checkmark",
    ["common-dropdown-icon-checkmark-yellow"] = "checkmark", ["common-dropdown-icon-radialtick-yellow"] = "checkmark",
    ["common-dropdown-icon-back"] = "blizzardArrow", ["common-dropdown-icon-back-disabled"] = "blizzardArrow",
    ["common-dropdown-icon-next"] = "blizzardArrow", ["common-dropdown-icon-next-disabled"] = "blizzardArrow",
    ["common-button-dropdown-open"] = "blizzardExpand", ["common-button-dropdown-openpressed"] = "blizzardExpandPressed",
    ["common-button-dropdown-closed"] = "blizzardExpand", ["common-button-dropdown-closedpressed"] = "blizzardExpandPressed",
    ["redbutton-exit"] = "blizzardClose", ["redbutton-exit-pressed"] = "blizzardClosePressed",
    ["redbutton-exit-disabled"] = "blizzardCloseDisabled", ["redbutton-highlight"] = "blizzardCloseHover",
    ["redbutton-expand"] = "blizzardExpand", ["redbutton-expand-pressed"] = "blizzardExpandPressed",
    ["redbutton-expand-disabled"] = "disabled", ["redbutton-condense"] = "blizzardExpand",
    ["redbutton-condense-pressed"] = "blizzardExpandPressed", ["redbutton-condense-disabled"] = "disabled",
    ["redbutton-minicondense"] = "blizzardExpand", ["redbutton-minicondense-pressed"] = "blizzardExpandPressed",
    ["redbutton-minicondense-disabled"] = "disabled",
}

-- Exact UIButtonTemplate art kits present in upstream/live. These atlases
-- combine the glyph and native red button body, so preserving the original
-- texture as a desaturated alpha/luminance mask is the only lossless way to
-- remove the red while retaining Refresh/Delete/Cart/Visibility semantics.
local redButtonArtKits = {
    ["128-redbutton"] = true, ["128-redbutton-refresh"] = true, ["128-redbutton-exit"] = true,
    ["128-redbutton-arrowdown"] = true, ["128-redbutton-arrowupglow"] = true, ["128-redbutton-delete"] = true,
    ["128-redbutton-shoppingcart"] = true, ["128-redbutton-minus"] = true, ["128-redbutton-plus"] = true,
    ["128-redbutton-visibilityon"] = true, ["128-redbutton-visibilityoff"] = true,
    ["128-redbutton-cart-add"] = true, ["128-redbutton-cart-minus"] = true,
}

-- Expand the finite allowlist once. Always inspect the live atlas below:
-- pooled buttons can change art kits between two visits.
for kit in pairs(redButtonArtKits) do
    local close = kit == "128-redbutton-exit"
    acceptedAtlases[kit] = close and "blizzardClose" or "blizzardExpand"
    acceptedAtlases[kit .. "-pressed"] = close and "blizzardClosePressed" or "blizzardExpandPressed"
    acceptedAtlases[kit .. "-disabled"] = close and "blizzardCloseDisabled" or "disabled"
    acceptedAtlases[kit .. "-highlight"] = close and "blizzardCloseHover" or "blizzardExpandHover"
end
for k, r in pairs({ [""] = "blizzardArrow", ["-hover"] = "blizzardExpandHover", ["-open"] = "blizzardExpandHover",
    ["-pressed"] = "blizzardExpandPressed", ["-pressedhover"] = "blizzardExpandPressed", ["-disabled"] = "disabled" }) do
    acceptedAtlases["common-dropdown-a-button" .. k], acceptedAtlases["common-dropdown-a-button" .. k .. "-shadowless"] = r, r
end

-- The sixth getter is the highlight: it takes the hover role of its button.
-- TrackButton reads the third, the normal texture, once before the loop.
local NORMAL_GETTER_INDEX, HIGHLIGHT_GETTER_INDEX = 3, 6
local GETTER_SLOTS = 6
local buttonArtSlots = {
    "GetCheckedTexture", "GetDisabledCheckedTexture", "GetNormalTexture",
    "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture",
    "CheckedTexture", "DisabledCheckedTexture", "leftTexture2", "Icon", "Arrow",
}

local acceptedPaths = {
    ["interface\\buttons\\ui-checkbox-check"] = "checkmark", ["interface\\buttons\\ui-checkbox-check-disabled"] = "checkmark",
    ["interface\\common\\ui-dropdownradiochecks"] = "checkmark", ["interface\\buttons\\ui-plusbutton-up"] = "blizzardExpand",
    ["interface\\buttons\\ui-plusbutton-down"] = "blizzardExpandPressed", ["interface\\buttons\\ui-plusbutton-hilight"] = "blizzardExpandHover",
    ["interface\\buttons\\ui-minusbutton-up"] = "blizzardExpand", ["interface\\buttons\\ui-minusbutton-down"] = "blizzardExpandPressed",
    ["common-button-dropdown-open"] = "blizzardExpand", ["common-button-dropdown-openpressed"] = "blizzardExpandPressed",
    ["common-button-dropdown-closed"] = "blizzardExpand", ["common-button-dropdown-closedpressed"] = "blizzardExpandPressed",
}

-- A texture still shows our tint within COLOR_OWN; its native color is
-- classified within COLOR_NATIVE.
local ColorMatches, Public, IsForbidden = Safety.ColorMatches, Safety.Public, Safety.IsForbidden
local COLOR_OWN, COLOR_NATIVE = Safety.COLOR_OWN, Safety.COLOR_NATIVE
local applyPass = 0
local deferredButtons = setmetatable({}, { __mode = "k" })
local deferredTextures = setmetatable({}, { __mode = "k" })

local function ReadVertex(texture) return Safety.ReadColor(texture, "GetVertexColor") end
local function ReadDesaturated(texture) return Safety.Read(texture, "IsDesaturated") == true or nil end
local function Getter(object, name) return (Safety.Call(object, name)) end

-- Settings rows and pooled buttons show the same few atlases and files on
-- every visit. Each distinct name is lowered (and each path matched) once;
-- a cache is dropped when it reaches LOOKUP_CACHE_LIMIT names.
local LOOKUP_CACHE_LIMIT = 512
local lowerAtlases = { values = {}, count = 0 }
local pathRoles = { values = {}, count = 0 }

local function Remember(cache, key, value)
    if cache.count >= LOOKUP_CACHE_LIMIT then
        for oldKey in pairs(cache.values) do cache.values[oldKey] = nil end
        cache.count = 0
    end
    cache.values[key] = value
    cache.count = cache.count + 1
    return value
end

local function AtlasKey(texture)
    if not Safety.Public(texture) then return nil end
    local atlas = Safety.Read(texture, "GetAtlas")
    if type(atlas) ~= "string" then return nil end
    return lowerAtlases.values[atlas] or Remember(lowerAtlases, atlas, atlas:lower())
end

-- The color role of a texture file path, or false.
local function PathRole(path)
    local role = pathRoles.values[path]
    if role == nil then
        local key = path:gsub("/", "\\"):lower():gsub("%.blp$", ""):gsub("%.tga$", "")
        role = Remember(pathRoles, path, acceptedPaths[key] or false)
    end
    return role
end

local function CheckedCall(object, name)
    local method = object[name]
    if type(method) == "function" then return (method(object)) end
end

local function ReadString(texture, fn)
    if type(fn) ~= "function" then return nil end
    local v = fn(texture)
    if type(v) == "string" and not (isSecretValue and isSecretValue(v)) then return v end
end

-- With an art record, every slot supplies the same public values used for
-- classification so warm revisits can verify unchanged art without re-matching.
local function AssetRole(texture, art, slot)
    if type(texture) ~= "table" or (isSecretValue and isSecretValue(texture)) then texture = nil end
    local atlas, path, file
    if texture and not IsForbidden(texture) then
        atlas = ReadString(texture, texture.GetAtlas)
        if atlas then
            local role = acceptedAtlases[lowerAtlases.values[atlas] or Remember(lowerAtlases, atlas, atlas:lower())]
            if role then return role end
        end
        path = ReadString(texture, texture.GetTextureFilePath)
        if path then
            local role = PathRole(path)
            if role then return role end
        end
        file = ReadString(texture, texture.GetTexture)
        if file then
            local role = PathRole(file)
            if role then return role end
        end
    end
    if art then
        local base = slot * 4
        art[base], art[base + 1], art[base + 2], art[base + 3] = texture, atlas, path, file
    end
    return false
end

function Checkmarks.IsRedButtonArtKit(artKit)
    return type(artKit) == "string" and redButtonArtKits[artKit:lower()] == true
end

local function IsCloseRole(role)
    return role == "blizzardClose" or role == "blizzardClosePressed"
        or role == "blizzardCloseHover" or role == "blizzardCloseDisabled"
end

local function OwnerSet(owner)
    if owner == nil then return nil end
    local set = Checkmarks.owners[owner]
    if not set then
        set = setmetatable({}, { __mode = "k" })
        Checkmarks.owners[owner] = set
    end
    return set
end

local function BindTexture(texture, state, owner)
    if state.owner ~= nil and state.owner ~= owner then
        local oldSet = Checkmarks.owners[state.owner]
        if oldSet then oldSet[texture] = nil end
    end
    state.owner = owner
    local set = OwnerSet(owner)
    if set then set[texture] = true end
end

local function ApplyTexture(texture, owner, forcedRole)
    if not NS.DB or not NS.DB.enabled or not Safety.Public(texture) or type(texture) ~= "table"
        or not Safety.CanDecorate(texture, not NS.IsCombatLocked()) then return false end
    local colorRole = forcedRole or AssetRole(texture)
    if not colorRole or not Safety.ReadableMethod(texture, "SetVertexColor") then return false end
    local r, g, b, a = ReadVertex(texture)
    if not r then return false end
    local state = Checkmarks.states[texture]
    if state and not ColorMatches(state.applied, r, g, b, a, COLOR_OWN)
        and not ColorMatches(state.original, r, g, b, a, COLOR_NATIVE) then
        return false
    end
    if not state then
        state = {
            original = { r, g, b, a },
            originalDesaturated = ReadDesaturated(texture),
            colorRole = colorRole,
        }
        Checkmarks.states[texture] = state
        Checkmarks.count = Checkmarks.count + 1
    end
    state.colorRole = colorRole
    BindTexture(texture, state, owner)

    -- Blizzard's selected atlases are yellow. Desaturating first turns their
    -- alpha/luminance into a neutral mask, allowing the full RGB token range.
    local desaturate = Safety.ReadableMethod(texture, "SetDesaturated")
    if desaturate then desaturate(texture, true) end
    local applied = state.applied or {}
    local tokenR, tokenG, tokenB, tokenA = NS.Theme.GetColor(colorRole)
    applied[1], applied[2], applied[3] = tokenR, tokenG, tokenB
    applied[4] = tokenA * (state.original[4] or 1)
    texture:SetVertexColor(applied[1], applied[2], applied[3], applied[4])
    state.applied = applied
    state.appliedDesaturated = desaturate and true or nil
    state.applyPass = applyPass
    return true
end

local function RestoreTexture(texture, state)
    if not Safety.CanDecorate(texture, not NS.IsCombatLocked()) then return false end
    state = state or Checkmarks.states[texture]
    if not state then return false end
    local r, g, b, a = ReadVertex(texture)
    -- Color and desaturation are separate properties. A foreign color edit
    -- does not transfer the desaturation this owner applied.
    if r and state.appliedDesaturated ~= nil and Safety.ReadableMethod(texture, "SetDesaturated")
        and ReadDesaturated(texture) == state.appliedDesaturated then
        texture:SetDesaturated(state.originalDesaturated == true)
    end
    if r and ColorMatches(state.applied, r, g, b, a, COLOR_OWN) then
        local original = state.original
        texture:SetVertexColor(original[1], original[2], original[3], original[4])
    end
    local set = state.owner ~= nil and Checkmarks.owners[state.owner] or nil
    if set then set[texture] = nil end
    Checkmarks.states[texture] = nil
    Checkmarks.count = math.max(0, Checkmarks.count - 1)
    return true
end

-- Dedicated adapters may bind an exact, source-verified Blizzard texture to a
-- theme role without adding that asset to the global atlas inventory. This is
-- intentionally texture-scoped: callers remain responsible for proving that
-- the region is decorative rather than semantic content.
function Checkmarks.TrackTexture(texture, owner, colorRole)
    if not NS.DB or not NS.DB.enabled
        or type(colorRole) ~= "string" then
        return false
    end
    local applied = ApplyTexture(texture, owner, colorRole)
    -- The theme pass (Checkmarks.Apply) repaints it with this role: the
    -- allowlist does not know the asset.
    if applied then Checkmarks.states[texture].boundRole = colorRole end
    return applied
end

function Checkmarks.UntrackTexture(texture, owner)
    local state = Public(texture) and texture and Checkmarks.states[texture]
    if not state or (owner ~= nil and state.owner ~= owner) then return false end
    return RestoreTexture(texture, state)
end

-- A no-op rebind still needs the same owner, role, theme, applied color and desaturation, including the native state.
function Checkmarks.StillApplied(texture, owner, colorRole, nativeDesaturated)
    local state = Public(texture) and texture and Checkmarks.states[texture]
    if not state or state.owner ~= owner or state.boundRole ~= colorRole or state.colorRole ~= colorRole
        or not NS.DB or not NS.DB.enabled or not Safety.CanDecorate(texture, not NS.IsCombatLocked()) then
        return false
    end
    if state.appliedDesaturated ~= true or ReadDesaturated(texture) ~= true
        or nativeDesaturated ~= nil and (state.originalDesaturated == true) ~= (nativeDesaturated == true) then
        return false
    end
    local applied = state.applied
    local r, g, b, a = ReadVertex(texture)
    if not r or not ColorMatches(applied, r, g, b, a, COLOR_OWN) then return false end
    local tokenR, tokenG, tokenB, tokenA = NS.Theme.GetColor(colorRole)
    return applied[1] == tokenR and applied[2] == tokenG and applied[3] == tokenB
        and applied[4] == tokenA * (state.original[4] or 1)
end

-- Window actions are deliberately stricter than the color allowlist. A lone
-- plus/minus texture or a suggestive field name is not enough: Blizzard uses
-- both for steppers, lists and semantic actions. Only complete known
-- Normal/Pushed atlas pairs receive an action meaning.
local windowActionPairs = {
    ["redbutton-exit"] = { pushed = "redbutton-exit-pressed", disabled = "redbutton-exit-disabled", kind = "close" },
    ["128-redbutton-exit"] = { pushed = "128-redbutton-exit-pressed", disabled = "128-redbutton-exit-disabled", kind = "close" },
    ["redbutton-expand"] = { pushed = "redbutton-expand-pressed", disabled = "redbutton-expand-disabled", kind = "maximize" },
    ["redbutton-condense"] = { pushed = "redbutton-condense-pressed", disabled = "redbutton-condense-disabled", kind = "minimize" },
    ["redbutton-minicondense"] = { pushed = "redbutton-minicondense-pressed", disabled = "redbutton-minicondense-disabled", kind = "minimize" },
    ["128-redbutton-plus"] = { pushed = "128-redbutton-plus-pressed", disabled = "128-redbutton-plus-disabled", kind = "add" },
    ["128-redbutton-minus"] = { pushed = "128-redbutton-minus-pressed", disabled = "128-redbutton-minus-disabled", kind = "remove" },
}

-- get reads the button's state textures (Getter, or ButtonGetter below).
-- normal: the button's normal texture, which the caller has already read.
local function DetectAction(button, get, normal)
    normal = AtlasKey(normal)
    local definition = normal and windowActionPairs[normal] or nil
    if not definition
        or AtlasKey(get(button, "GetPushedTexture")) ~= definition.pushed then
        return nil
    end
    local disabled = get(button, "GetDisabledTexture")
    if not Safety.Public(disabled) or disabled and AtlasKey(disabled) ~= definition.disabled then return nil end
    return definition.kind
end

function Checkmarks.DetectWindowAction(button)
    if not Safety.Public(button) or not button then return nil end
    return DetectAction(button, Getter, Getter(button, "GetNormalTexture"))
end

function Checkmarks.GetWindowAction(button)
    if not Safety.Public(button) or not button then return nil end
    local detected = Checkmarks.DetectWindowAction(button)
    if detected then return detected end
    if NS.WindowActionSkin.HasOwnedStates(button) then
        return NS.WindowActionSkin.GetKind(button)
    end
    return NS.WindowActionSkin.GetExplicitKind(button)
end

local function Field(object, name)
    if not Safety.Public(object) then return nil end
    local value = Safety.Field(object, name)
    if Safety.Public(value) then return value or nil end
    return nil
end

local function CanTrack(button)
    return Safety.Public(button) and Safety.CanDecorate(button, not NS.IsCombatLocked())
end

-- Getters of a button CanTrack accepted (a table that is not forbidden).
-- TrackButton reads its fields directly for the same reason.
local ButtonGetter = CheckedCall

-- Recycled buttons cache negative art matches by texture identity, atlas and path. False records the first miss.
local buttonArt = setmetatable({}, { __mode = "k" })
local ART_SLOTS = #buttonArtSlots

-- The strings use the same normalization as the classification pass.
local function ReadArt(button, art)
    local slots, getters, isSecret = buttonArtSlots, GETTER_SLOTS, isSecretValue
    for slot = 1, ART_SLOTS do
        local value = button[slots[slot]]
        if slot <= getters then value = type(value) == "function" and value(button) end
        local base = slot * 4
        if type(value) ~= "table" then
            if art[base] ~= nil then return false end
        elseif (isSecret and isSecret(value)) or art[base] ~= value then
            return false
        elseif IsForbidden(value) then
            if art[base + 1] ~= nil or art[base + 2] ~= nil or art[base + 3] ~= nil then return false end
        else
            local atlas = ReadString(value, value.GetAtlas)
            local path = ReadString(value, value.GetTextureFilePath)
            local file = ReadString(value, value.GetTexture)
            if art[base + 1] ~= atlas or art[base + 2] ~= path or art[base + 3] ~= file then return false end
        end
    end
    return true
end

-- Applies the role of each slot's texture; changed, and whether any slot had one.
local function ApplyArtRoles(button, owner, normal, art)
    local changed, recognized = false, false
    local normalRole = (type(normal) == "table" or art and art[NORMAL_GETTER_INDEX * 4]) and AssetRole(normal, art, NORMAL_GETTER_INDEX)
    if normalRole then art = nil end
    local highlightRole
    if normalRole == "blizzardExpand" then
        highlightRole = "blizzardExpandHover"
    elseif IsCloseRole(normalRole) then
        highlightRole = "blizzardCloseHover"
    end
    for index = 1, GETTER_SLOTS do
        local texture, role = normal, normalRole
        if index ~= NORMAL_GETTER_INDEX then
            local getter = button[buttonArtSlots[index]]
            if type(getter) == "function" then texture = getter(button) else texture = nil end
            role = index == HIGHLIGHT_GETTER_INDEX and highlightRole
            if not role and (type(texture) == "table" or art and art[index * 4]) then role = AssetRole(texture, art, index) end
        end
        if role then
            art = nil
            recognized = true
            changed = ApplyTexture(texture, owner, role) or changed
        end
    end
    for slot = GETTER_SLOTS + 1, ART_SLOTS do
        local texture = button[buttonArtSlots[slot]]
        local role = (type(texture) == "table" or art and art[slot * 4]) and AssetRole(texture, art, slot)
        if role then
            art = nil
            recognized = true
            changed = ApplyTexture(texture, owner, role) or changed
        end
    end
    return changed, recognized
end

-- A nested pass can replace this record. Only publish the observations from
-- the pass that still owns it.
local function RememberArt(button, art, noRole)
    if not noRole then
        buttonArt[button] = nil
    elseif not art then
        buttonArt[button] = false
    elseif buttonArt[button] == art then
        art.capturing = nil
    end
end

-- An empty layout frame needs no classifier. Test only whether a slot exists;
-- type avoids comparing restricted values with nil. CheckedCall and AssetRole
-- validate the actual method or texture when a widget supplies one.
local function HasButtonArt(button)
    for slot = 1, ART_SLOTS do
        if type(button[buttonArtSlots[slot]]) ~= "nil" then return true end
    end
    return false
end

-- A control can consume this pass's action before any native art is replaced.
function Checkmarks.TrackButton(button, owner, resolveAction)
    local db = NS.DB
    if not db or not db.enabled or not CanTrack(button) then
        if resolveAction then return false, Checkmarks.GetWindowAction(button) end
        return false
    end
    local art = buttonArt[button]
    if art and art.capturing then
        -- An interrupted pass may have filled only some slots.
        buttonArt[button], art = nil, nil
    end
    local scan = not (art and ReadArt(button, art))
    if scan and not HasButtonArt(button) then
        buttonArt[button], scan = nil, false
    end
    local actionSkin, actionKind = NS.WindowActionSkin
    local changed, recognized = false, false
    if scan then
        local normal = ButtonGetter(button, "GetNormalTexture")
        actionKind = DetectAction(button, ButtonGetter, normal)
        local snapshot
        if art ~= nil and not actionKind then
            snapshot = art or {}
            snapshot.capturing = true
            buttonArt[button] = snapshot
        end
        changed, recognized = ApplyArtRoles(button, owner, normal, snapshot)
        RememberArt(button, snapshot, not actionKind and not recognized)
    end
    if not actionKind and actionSkin.HasOwnedStates(button) then
        actionKind = actionSkin.GetKind(button)
    end
    actionKind = actionKind or actionSkin.GetExplicitKind(button)
    if actionKind then
        local action = actionSkin.Track(button, owner, actionKind)
        recognized = action ~= nil or recognized
        changed = action ~= nil or changed
    elseif actionSkin.IsApplied(button)
        and not actionSkin.HasOwnedStates(button) then
        -- A dynamic UIButton art kit changed to a non-action family. Keep the
        -- new semantic art and drop only our previous action layer.
        actionSkin.Disable(button, owner)
    end
    if recognized then
        Checkmarks.buttons[button] = true
        Checkmarks.buttonOwners[button] = owner
    end
    if resolveAction then return changed, actionKind end
    return changed
end

local function RestoreOwnedTexture(texture, owner)
    if not Public(texture) or type(texture) ~= "table" then return false end
    local state = Checkmarks.states[texture]
    if state and (owner == nil or state.owner == owner) then
        return RestoreTexture(texture, state)
    end
    return false
end

function Checkmarks.UntrackButton(button, owner)
    if not button then return false end
    NS.WindowActionSkin.Disable(button, owner)
    -- RestoreTexture drops each state, so a texture reached through two
    -- getters is restored once.
    local restored = false
    for index = 1, GETTER_SLOTS do
        restored = RestoreOwnedTexture(Getter(button, buttonArtSlots[index]), owner) or restored
    end
    for slot = GETTER_SLOTS + 1, ART_SLOTS do
        restored = RestoreOwnedTexture(Field(button, buttonArtSlots[slot]), owner) or restored
    end
    Checkmarks.buttons[button] = nil
    Checkmarks.buttonOwners[button] = nil
    return restored
end

local function TrackSingleFrame(frame, owner, buttonTracked)
    if not frame then return false end
    local changed = not buttonTracked and Checkmarks.TrackButton(frame, owner) or false
    changed = ApplyTexture(Field(frame, "Check"), owner) or changed
    local name = Safety.Read(frame, "GetName")
    if type(name) == "string" and name ~= "" then
        changed = ApplyTexture(_G[name .. "Check"], owner) or changed
    end
    return changed
end

local function HasReadableChildren(frame)
    return type(frame) == "table" and not IsForbidden(frame) and Safety.ReadableMethod(frame, "GetChildren") ~= nil
end

local function TrackOneChildButton(child, owner, traversal, _, _, changed)
    if Public(child) then
        if traversal then traversal.append(traversal, child) end
        return Checkmarks.TrackButton(child, owner) or changed, false
    end
    return changed, false
end

-- A secret child (12.1 Hierarchy aspect) is skipped.
-- buttonTracked: a frame walk already ran TrackButton on frame as a child of
-- its visited parent in this same pass (GenericWindows TraverseTree), so only
-- its Check textures and its own children remain.
function Checkmarks.TrackFrame(frame, owner, buttonTracked, traversal, singleNode)
    local changed = TrackSingleFrame(frame, owner, buttonTracked)
    -- Only a fresh public zero can confirm a cached row has no child buttons.
    if singleNode and Safety.Read(frame, "GetNumChildren") == 0 then return changed end
    if not HasReadableChildren(frame) then return changed end
    if traversal then traversal.collected = true end
    return Safety.ReduceArgs(TrackOneChildButton, owner, traversal, nil, nil, changed, frame:GetChildren())
end

local function PushChild(child, queue, depths, visited, depth, maxNodes)
    if #queue >= maxNodes then return maxNodes, true end
    if Public(child) and child and not visited[child] then
        local nextIndex = #queue + 1
        queue[nextIndex], depths[nextIndex] = child, depth
    end
    return maxNodes, #queue >= maxNodes
end

-- 12.1 can return a secret child (Hierarchy aspect); a secret is never used
-- as a key or visited.
local function AppendChildren(queue, depths, visited, depth, maxNodes, ...)
    if #queue < maxNodes then return Safety.ReduceArgs(PushChild, queue, depths, visited, depth, maxNodes, ...) end
end

-- Walk scratch, reused because Settings rows are walked on every ScrollBox
-- initialization. A nested walk (none is expected) gets its own tables.
local walkQueue, walkDepths, walkVisited = {}, {}, {}
local walkBusy = false

local function ClearWalk(queue, depths, visited)
    for index = #queue, 1, -1 do
        queue[index] = nil
        depths[index] = nil
    end
    for node in pairs(visited) do visited[node] = nil end
end

-- Breadth-first walk over a bounded Blizzard frame tree. With trackableOnly,
-- a node that cannot be decorated is neither visited, counted nor expanded.
local function Walk(queue, depths, visited, root, owner, maxDepth, maxNodes, trackableOnly, visit)
    queue[1], depths[1] = root, 0
    local head, nodes, changed = 1, 0, false
    while head <= #queue and nodes < maxNodes do
        local current, depth = queue[head], depths[head]
        head = head + 1
        if current and not visited[current] then
            visited[current] = true
            if not trackableOnly or CanTrack(current) then
                nodes = nodes + 1
                changed = visit(current, owner) or changed
                if depth < maxDepth and HasReadableChildren(current) then
                    AppendChildren(queue, depths, visited, depth + 1, maxNodes, current:GetChildren())
                end
            end
        end
    end
    return changed, nodes
end

local function FinishWalk(...)
    return true, Walk(...)
end

-- One walk is one boundary: a visit that raises is reported, and the shared
-- scratch is cleared and released either way.
local function WalkControlTree(root, owner, maxDepth, maxNodes, trackableOnly, visit)
    if walkBusy then
        return Walk({}, {}, {}, root, owner, maxDepth, maxNodes, trackableOnly, visit)
    end
    walkBusy = true
    local finished, changed, nodes = Safety.Dispatch(FinishWalk, walkQueue, walkDepths, walkVisited,
        root, owner, maxDepth, maxNodes, trackableOnly, visit)
    ClearWalk(walkQueue, walkDepths, walkVisited)
    walkBusy = false
    if not finished then return false, 0 end
    return changed, nodes
end

local function TrackScopedFrame(frame, scope)
    return TrackSingleFrame(frame, scope.owner, scope.buttons[frame] == false)
end

-- Dedicated adapters intentionally do not run the generic window traversal.
-- Walk only their own bounded Blizzard root after a successful OOC apply so
-- pre-created close, paging, expand and condense buttons receive the same
-- verified native-asset recoloring as generic windows.  No regions are
-- created here and explicit protected subtrees are never entered.
function Checkmarks.TrackControlTree(root, owner, options)
    if not NS.DB or not NS.DB.enabled or not root then
        return false, 0
    end
    options = type(options) == "table" and options or {}
    local maxDepth = math.max(0, math.min(12,
        math.floor(tonumber(options.maxDepth) or 8)))
    local maxNodes = math.max(1, math.min(1200,
        math.floor(tonumber(options.maxNodes) or 720)))
    local scope = options.buttonScope and options.buttonScope(owner)
    if scope then return WalkControlTree(root, scope, maxDepth, maxNodes, true, TrackScopedFrame) end
    return WalkControlTree(root, owner, maxDepth, maxNodes, true, TrackSingleFrame)
end

function Checkmarks.UntrackOwner(owner)
    NS.WindowActionSkin.DisableOwner(owner)
    local set = Checkmarks.owners[owner]
    local dropdowns, categoryLists, textures = {}, {}, {}
    if set then
        for object in pairs(set) do
            if Checkmarks.dropdowns[object] then
                dropdowns[#dropdowns + 1] = object
            elseif Checkmarks.settingsCategoryLists[object] then
                categoryLists[#categoryLists + 1] = object
            elseif Checkmarks.states[object] then
                textures[#textures + 1] = object
            end
        end
    end
    for index = 1, #dropdowns do Checkmarks.UntrackDropdown(dropdowns[index]) end
    for index = 1, #categoryLists do
        Checkmarks.UntrackSettingsCategories(categoryLists[index])
    end
    for index = 1, #textures do RestoreTexture(textures[index]) end
    for button, buttonOwner in pairs(Checkmarks.buttonOwners) do
        if buttonOwner == owner then
            Checkmarks.buttons[button] = nil
            Checkmarks.buttonOwners[button] = nil
        end
    end
    Checkmarks.owners[owner] = nil
    return true
end

local function FlushClosedRoot(root)
    local buttons, textures = deferredButtons[root], deferredTextures[root]
    if not buttons and not textures then return end
    deferredButtons[root], deferredTextures[root] = nil, nil
    if not NS.DB or not NS.DB.enabled then return end
    applyPass = applyPass + 1
    if buttons then
        for button in pairs(buttons) do
            if Checkmarks.buttons[button] then Checkmarks.TrackButton(button, Checkmarks.buttonOwners[button]) end
        end
    end
    if textures then
        for texture in pairs(textures) do
            local state = Checkmarks.states[texture]
            if state and state.applyPass ~= applyPass then ApplyTexture(texture, state.owner, state.boundRole) end
        end
    end
end

local function DeferItem(buckets, root, item)
    local bucket = buckets[root]
    if not bucket then
        bucket = setmetatable({}, { __mode = "k" })
        buckets[root] = bucket
    end
    bucket[item] = true
end

function Checkmarks.Apply()
    if not NS.DB then return false, "uninitialized" end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("checkmarks:apply", Checkmarks.Apply)
        return false, "combat"
    end
    if not NS.DB.enabled then return Checkmarks.Restore() end
    Checkmarks.RegisterLegacyDropdowns()
    applyPass = applyPass + 1
    local closedRoot = NS.Registry.ClosedWindowRoot
    local known = closedRoot and NS.Registry.ClosedCache() or nil
    for button in pairs(Checkmarks.buttons) do
        local root = closedRoot and closedRoot(button, known) or nil
        if root then
            DeferItem(deferredButtons, root, button)
        else
            Checkmarks.TrackButton(button, Checkmarks.buttonOwners[button])
        end
    end
    for texture, state in pairs(Checkmarks.states) do
        if state.applyPass ~= applyPass then
            local root = closedRoot and closedRoot(texture, known) or nil
            if root then
                DeferItem(deferredTextures, root, texture)
            else
                ApplyTexture(texture, state.owner, state.boundRole)
            end
        end
    end
    local count = 0
    for _ in pairs(Checkmarks.states) do count = count + 1 end
    Checkmarks.count = count
    return true, count
end

function Checkmarks.Restore()
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("checkmarks:restore", Checkmarks.Restore)
        return false, "combat"
    end
    for root in pairs(deferredButtons) do deferredButtons[root] = nil end
    for root in pairs(deferredTextures) do deferredTextures[root] = nil end
    NS.WindowActionSkin.Restore()
    Checkmarks.ReleaseMenus()
    for texture, state in pairs(Checkmarks.states) do RestoreTexture(texture, state) end
    Checkmarks.count = 0
    return true
end

local ownedColorKeys = {
    checkmark = true, blizzardYellow = true, blizzardArrow = true,
    blizzardExpand = true, blizzardExpandPressed = true, blizzardExpandHover = true,
    blizzardClose = true, blizzardClosePressed = true, blizzardCloseHover = true,
    blizzardCloseDisabled = true, disabled = true,
}
local pendingRoles, fullPass = {}, false
local function ApplyQueued()
    if fullPass then
        fullPass = false
        Checkmarks.Apply()
    else
        local closedRoot = NS.Registry.ClosedWindowRoot
        local known = closedRoot and NS.Registry.ClosedCache() or nil
        for texture, state in pairs(Checkmarks.states) do
            if pendingRoles[state.boundRole] then
                local root = closedRoot and closedRoot(texture, known) or nil
                if root then
                    DeferItem(deferredTextures, root, texture)
                else
                    ApplyTexture(texture, state.owner, state.boundRole)
                end
            end
        end
    end
    for role in pairs(pendingRoles) do pendingRoles[role] = nil end
end

function Checkmarks:OnThemeChanged(domain, key)
    if domain == "color" and key and not ownedColorKeys[key] then pendingRoles[key] = true
    elseif domain == "theme" or domain == "profile" or domain == "color" and ownedColorKeys[key] then fullPass = true
    else return end
    NS.Registry.QueueJob(ApplyQueued)
end

function Checkmarks.GetStatus() return { applied = Checkmarks.count } end

NS.Registry.AddListener(Checkmarks, Checkmarks.OnThemeChanged)
NS.Registry.RegisterRootFlush(FlushClosedRoot)

NS.CheckmarksShared = {
    Field = Field, Getter = Getter, CanTrack = CanTrack, OwnerSet = OwnerSet,
    WalkControlTree = WalkControlTree, ApplyTexture = ApplyTexture, RestoreOwnedTexture = RestoreOwnedTexture,
}
return Checkmarks
