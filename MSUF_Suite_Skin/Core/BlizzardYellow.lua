local _, NS = ...

-- Native gold and ordinary Blizzard labels share one bounded region pass. The
-- generated BlizzardFontNames whitelist covers existing FontObjects, while
-- bounded adapters recolor later FontStrings when Blizzard exposes them.
-- Global color constants are never read or written: BuffFrame and other 12.1
-- secret-data paths consume those tables directly, so addon ownership would
-- taint their execution.
local BlizzardYellow = {
    states = setmetatable({}, { __mode = "k" }),
    directStates = setmetatable({}, { __mode = "k" }),
    appliedCount = 0,
    directCount = 0,
}
NS.BlizzardYellow = BlizzardYellow

local Safety = NS.Safety
local ColorMatches, ReadColor, IsForbidden = Safety.ColorMatches, Safety.ReadColor, Safety.IsForbidden
local COLOR_OWN, COLOR_NATIVE = Safety.COLOR_OWN, Safety.COLOR_NATIVE
local abs = math.abs

-- Native GameFontNormal-family gold.
local NATIVE_R, NATIVE_G, NATIVE_B = 1.000, 0.820, 0.000

-- The configured color, refreshed at every entry point. Reused so that
-- pooled rows can be tracked without allocating.
local desired = { 0, 0, 0, 1 }

local nativeWindows = true
local function RefreshDesiredColor()
    -- Drop the previous native window regions once. The active addon adapters
    -- and API clients submit their own regions again after a window switch.
    local windows = NS.DB.blizzardWindowsEnabled ~= false
    if nativeWindows ~= windows and not NS.IsCombatLocked() then
        if not windows then BlizzardYellow.Restore() end
        nativeWindows = windows
    end
    desired[1], desired[2], desired[3], desired[4] = NS.Theme.GetColor("blizzardYellow")
end

-- Classifies Blizzard's own gold; its alpha does not matter. r, g, b come
-- from ReadTextColor, which returns only readable numbers, so this is
-- Safety.SameColor without its secret and type checks (one call per text on
-- every pooled row refresh).
local function IsNativeYellow(r, g, b)
    return abs(r - NATIVE_R) <= COLOR_NATIVE and abs(g - NATIVE_G) <= COLOR_NATIVE
        and abs(b - NATIVE_B) <= COLOR_NATIVE
end

local function CopyColor(target, source)
    target[1], target[2], target[3], target[4] = source[1], source[2], source[3], source[4]
    return target
end

local function SetTextColor(object, color)
    if not Safety.CanDecorate(object, not NS.IsCombatLocked()) then return false end
    object:SetTextColor(color[1], color[2], color[3], color[4])
    return true
end

-- Text color as plain numbers. Secret or missing colors read as nil and are
-- never compared or tracked.
local function ReadTextColor(object)
    if not Safety.Public(object) then return nil end
    local r, g, b, a = ReadColor(object, "GetTextColor")
    -- ReadColor rejects forbidden targets before any method lookup. Only
    -- admitted colors need a setter or the protection check at paint time.
    if r and type(object.SetTextColor) == "function" then return r, g, b, a end
    return nil
end

-- GetRegions produces many non-text regions on a talent page. Its caller
-- already checked the object and looked in this cache. Store only a readable
-- native kind, so a restricted region can be rediscovered on its next pass.
local fontStringRegions = setmetatable({}, { __mode = "k" })

local function ClassifyRegion(region)
    if IsForbidden(region) then return nil end
    local getType = region.GetObjectType
    if type(getType) ~= "function" then return nil end
    local kind = getType(region)
    if not Safety.Public(kind) or type(kind) ~= "string" then return nil end
    local known = kind == "FontString"
    fontStringRegions[region] = known
    return known
end

local function IsFontString(region)
    if not Safety.Public(region) or type(region) ~= "table" then return false end
    local known = fontStringRegions[region]
    if known ~= nil then return known end
    return ClassifyRegion(region)
end

-- Catalog fonts by name, verified once. A name whose font does not exist
-- yet (its load-on-demand addon has not loaded) is checked again on the
-- next apply; no apply enumerates every client font.
local fontObjects = {}

local function CatalogFont(name)
    local object = fontObjects[name]
    if object == nil then
        local candidate = _G[name]
        if Safety.Public(candidate) and type(candidate) == "table" and Safety.Read(candidate, "GetObjectType") == "Font" then
            object = candidate
            fontObjects[name] = object
        end
    end
    return object
end

local function RestoreObject(object, state)
    local r, g, b, a = ReadTextColor(object)
    if not r or not ColorMatches(state.applied, r, g, b, a, COLOR_OWN) then
        return false
    end
    if state.vertex and Safety.CanDecorate(object, not NS.IsCombatLocked()) then
        local vr, vg, vb, va = ReadColor(object, "GetVertexColor")
        if vr == 1 and vg == 1 and vb == 1 and va == 1 then
            object:SetVertexColor(unpack(state.vertex))
        end
    end
    return SetTextColor(object, state.original)
end

-- Only use the white Highlight family on ordinary labels in the windows
-- already being skinned. Global Highlight fonts are also used by other
-- addons, item names and unit frames. Never recolor the font itself.
local bodyFonts = setmetatable({}, { __mode = "k" })
local function IsBodyFont(font)
    if not font then return false end
    if bodyFonts[font] then return true end
    if font == GameFontHighlight or font == GameFontHighlightSmall then return true end
    local name = Safety.Read(font, "GetName")
    if type(name) == "string" and (name:match("^GameFontHighlight") or name:match("^UserScaledFontGameHighlight")) then
        for _, entry in ipairs(NS.BlizzardFontNames) do
            if name == entry and CatalogFont(entry) == font then
                bodyFonts[font] = true
                return true
            end
        end
    end
    return false
end

local function FieldIs(parent, key, label)
    local value = parent[key]
    return Safety.Public(value) and value == label
end

local function IsBodyLabel(label, state)
    if not IsBodyFont(Safety.Read(label, "GetFontObject")) then return false end
    local parent = Safety.Read(label, "GetParent")
    if not Safety.CanAccessFrame(parent) or Safety.Read(parent, "IsEnabled") == false then return false end
    if FieldIs(parent, "Title", label) or FieldIs(parent, "TitleText", label) then return false end
    local owner = NS.AdapterKit.textOwners[label]
    if owner and owner ~= state or NS.QuestText.colors[label] then return false end
    return FieldIs(parent, "Label", label) or FieldIs(parent, "Text", label)
        or FieldIs(parent, "Description", label) or FieldIs(parent, "Body", label)
end

local function ApplyBody(label, states, state, r, g, b, a)
    local own = state and ColorMatches(state.applied, r, g, b, a, COLOR_OWN)
    if not own and (r ~= 1 or g ~= 1 or b ~= 1) or not IsBodyLabel(label, state) then
        if state then
            -- A disabled or rebound control can keep its RGB. Give it back
            -- before forgetting the original, or retain it during lockdown.
            if own and not SetTextColor(label, state.original) then return false end
            if NS.AdapterKit.textOwners[label] == state then NS.AdapterKit.textOwners[label] = nil end
            states[label] = nil
        end
        return false
    end
    local red, green, blue, alpha = NS.Theme.GetColor("text")
    -- Only a readback is quantized. Never discard a deliberate 1/255 edit.
    if own and ColorMatches(state.applied, red, green, blue, alpha, 0) then return true end
    if not Safety.CanDecorate(label, not NS.IsCombatLocked()) then return false end
    if not state then
        state = { role = "text", original = { r, g, b, a }, applied = {} }
        states[label] = state
        NS.AdapterKit.textOwners[label] = state
    end
    label:SetTextColor(red, green, blue, alpha)
    local applied = state.applied
    applied[1], applied[2], applied[3], applied[4] = red, green, blue, alpha
    return true
end

-- Settings uses GameFontNormal for ordinary text and rebinds the same
-- FontString to different fonts as controls are selected or disabled. Keep
-- one original across the generic window pass and the explicit binding.
-- MinimalSliderWithSteppers also multiplies its FontStrings by native
-- gold or gray. Leave unrelated tint values and restricted regions alone.
local function ClearSliderTint(label, state)
    local r, g, b, a = ReadColor(label, "GetVertexColor")
    if not r or not Safety.HasMethod(label, "SetVertexColor") then return end
    if not IsNativeYellow(r, g, b)
        and not (abs(r - .5) <= COLOR_NATIVE and abs(g - .5) <= COLOR_NATIVE and abs(b - .5) <= COLOR_NATIVE) then return end
    local vertex = state.vertex or {}
    vertex[1], vertex[2], vertex[3], vertex[4] = r, g, b, a
    state.vertex = vertex
    label:SetVertexColor(1, 1, 1, 1)
    return true
end

local function PaintSetting(label, state, r, g, b, a, force)
    local red, green, blue, alpha = NS.Theme.GetColor(state.role)
    if force or not ColorMatches(state.applied, red, green, blue, alpha, 0)
        or not ColorMatches(state.applied, r, g, b, a, COLOR_OWN) then
        if not Safety.CanDecorate(label, not NS.IsCombatLocked()) then return false end
        label:SetTextColor(red, green, blue, alpha)
        local applied = state.applied
        applied[1], applied[2], applied[3], applied[4] = red, green, blue, alpha
    end
    return true
end

function BlizzardYellow.SetSettingsText(labels, label, role, slider)
    if not label or not IsFontString(label) or not NS.DB or not NS.DB.enabled or NS.DB.blizzardWindowsEnabled == false then return end
    local state = BlizzardYellow.directStates[label]
    local owner = NS.AdapterKit.textOwners[label]
    if owner and owner ~= state or NS.QuestText.colors[label] then return end
    local r, g, b, a = ReadTextColor(label)
    if not r or not Safety.CanDecorate(label, not NS.IsCombatLocked()) then return end
    if not state then
        state = { original = { r, g, b, a }, applied = { r, g, b, a } }
        BlizzardYellow.directStates[label] = state
    elseif not ColorMatches(state.applied, r, g, b, a, COLOR_OWN) then
        local original = state.original
        original[1], original[2], original[3], original[4] = r, g, b, a
    end
    if owner == state then NS.AdapterKit.textOwners[label] = nil end
    labels[label] = state
    state.settings, state.role = true, role
    PaintSetting(label, state, r, g, b, a, slider and ClearSliderTint(label, state))
end

function BlizzardYellow.ReleaseSettings(labels)
    for label, state in pairs(labels) do
        if BlizzardYellow.directStates[label] == state then
            RestoreObject(label, state)
            BlizzardYellow.directStates[label] = nil
        end
    end
end

-- Keep gold and primary independent even when both palettes are white.
local function ApplyObject(object, states)
    local r, g, b, a = ReadTextColor(object)
    if not r then return false end
    local state = states[object]
    if state and state.settings then
        return ColorMatches(state.applied, r, g, b, a, COLOR_OWN) and PaintSetting(object, state, r, g, b, a)
    end
    -- A recycled category can replace its gold font with Highlight while
    -- both display white. A verified font change starts a new binding.
    if state and state.font and nativeWindows and r == 1 and g == 1 and b == 1
        and state.font ~= Safety.Read(object, "GetFontObject") and IsBodyLabel(object) then
        state, states[object] = nil, nil
    end
    if state and state.role == "text" then
        if ApplyBody(object, states, state, r, g, b, a) then return true end
        state = states[object]
        if state then return false end
    end
    if state then
        local applied = state.applied
        local aa = applied[4] or 1
        if abs(r - applied[1]) <= COLOR_OWN and abs(g - applied[2]) <= COLOR_OWN
            and abs(b - applied[3]) <= COLOR_OWN and abs(a - aa) <= COLOR_OWN then
            if applied[1] == desired[1] and applied[2] == desired[2]
                and applied[3] == desired[3] and aa == desired[4] then return true end
        elseif not IsNativeYellow(r, g, b) then
            return false
        end
    elseif not IsNativeYellow(r, g, b) then
        if nativeWindows and object.GetFontObject and r == 1 and g == 1 and b == 1
            and states == BlizzardYellow.directStates then
            return ApplyBody(object, states, nil, r, g, b, a)
        end
        return false
    end
    if not SetTextColor(object, desired) then return false end
    if not state then
        state = { original = { r, g, b, a }, applied = {} }
        if states == BlizzardYellow.directStates then state.font = Safety.Read(object, "GetFontObject") end
        states[object] = state
    end
    CopyColor(state.applied, desired)
    return true
end

-- A verified selected dropdown label may already equal the configured source
-- color by the time its pooled FontString is exposed. Record its native origin
-- explicitly so disabling MapkoSkin remains reversible even for late rows.
local function ApplyKnownNativeObject(object)
    local r, g, b, a = ReadTextColor(object)
    if not r then return false end
    if BlizzardYellow.directStates[object] then
        return ApplyObject(object, BlizzardYellow.directStates)
    end
    if not IsNativeYellow(r, g, b) and not ColorMatches(desired, r, g, b, a, COLOR_OWN) then return false end

    if not SetTextColor(object, desired) then return false end
    BlizzardYellow.directStates[object] = {
        original = { NATIVE_R, NATIVE_G, NATIVE_B, a },
        applied = CopyColor({}, desired),
    }
    return true
end

local function CountStates(states)
    local count = 0
    for _ in pairs(states) do count = count + 1 end
    return count
end

local deferredLabels = setmetatable({}, { __mode = "k" })

local function FlushClosedRoot(root)
    local labels = deferredLabels[root]
    if not labels then return end
    deferredLabels[root] = nil
    if not NS.DB or not NS.DB.enabled then return end
    RefreshDesiredColor()
    local direct = BlizzardYellow.directStates
    for object in pairs(labels) do
        if direct[object] then ApplyObject(object, direct) end
    end
end

function BlizzardYellow.Restore()
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("blizzard-yellow:restore", BlizzardYellow.Restore)
        return false, "combat"
    end
    for root in pairs(deferredLabels) do deferredLabels[root] = nil end
    for object, state in pairs(BlizzardYellow.states) do
        RestoreObject(object, state)
        BlizzardYellow.states[object] = nil
    end
    for object, state in pairs(BlizzardYellow.directStates) do
        RestoreObject(object, state)
        if state.role == "text" and not state.settings then NS.AdapterKit.textOwners[object] = nil end
        BlizzardYellow.directStates[object] = nil
    end
    BlizzardYellow.appliedCount = 0
    BlizzardYellow.directCount = 0
    return true
end

local function CanTrack(frame)
    return NS.DB and NS.DB.enabled and Safety.Public(frame)
        and type(frame) == "table" and not IsForbidden(frame)
end

local function TrackRegionChunk(record, isSecret, known, states, count, n, r1, r2, r3, r4, ...)
    if isSecret ~= nil and isSecret(r1) then
        if record then record.regions = false end
    elseif type(r1) == "table" then
        local fontString = known[r1]
        if fontString == nil then
            fontString = ClassifyRegion(r1)
            if fontString == nil and record then record.regions = false end
        end
        if fontString then
            if record then record[#record + 1] = r1 end
            if ApplyObject(r1, states) then count = count + 1 end
        end
    end
    if n >= 2 then
        if isSecret ~= nil and isSecret(r2) then
            if record then record.regions = false end
        elseif type(r2) == "table" then
            local fontString = known[r2]
            if fontString == nil then
                fontString = ClassifyRegion(r2)
                if fontString == nil and record then record.regions = false end
            end
            if fontString then
                if record then record[#record + 1] = r2 end
                if ApplyObject(r2, states) then count = count + 1 end
            end
        end
    end
    if n >= 3 then
        if isSecret ~= nil and isSecret(r3) then
            if record then record.regions = false end
        elseif type(r3) == "table" then
            local fontString = known[r3]
            if fontString == nil then
                fontString = ClassifyRegion(r3)
                if fontString == nil and record then record.regions = false end
            end
            if fontString then
                if record then record[#record + 1] = r3 end
                if ApplyObject(r3, states) then count = count + 1 end
            end
        end
    end
    if n >= 4 then
        if isSecret ~= nil and isSecret(r4) then
            if record then record.regions = false end
        elseif type(r4) == "table" then
            local fontString = known[r4]
            if fontString == nil then
                fontString = ClassifyRegion(r4)
                if fontString == nil and record then record.regions = false end
            end
            if fontString then
                if record then record[#record + 1] = r4 end
                if ApplyObject(r4, states) then count = count + 1 end
            end
        end
    end
    if n > 4 then return TrackRegionChunk(record, isSecret, known, states, count, n - 4, ...) end
    return count
end

-- 12.1 can return secret regions (Hierarchy aspect); they are skipped before
-- any comparison or lookup. Every node of a window pass comes here with all
-- its regions, so Safety.Public and IsFontString's cache are inlined. With a
-- record (TrackNode), the FontStrings are also appended to it, and a secret
-- region leaves it unusable (record.regions = false).
local function TrackRegions(record, ...)
    local n = select("#", ...)
    if n == 0 then return 0 end
    return TrackRegionChunk(record, issecretvalue, fontStringRegions, BlizzardYellow.directStates, 0, n, ...)
end

-- Blizzard initializes a pooled row again on every scroll, and its nodes keep
-- their regions; a skinned surface or control is tracked again on every show
-- and skin. Each node's FontStrings are recorded with its region count
-- and revisited directly while the count stays. A region is never destroyed,
-- so the set changes only by a new region (the count grows) or a reparented
-- one; row templates create theirs once. A secret count or region (Hierarchy
-- aspect) is never recorded: that node takes the full pass, as before.
-- SimpleHTML is the exception: every SetText destroys its FontStrings, so a
-- kept one (record or color state) is a dead object whose every method raises
-- "Wrong object type". Its text is colored through SetTextColor(textType).
local nodeFontStrings = setmetatable({}, { __mode = "k" })

local function TrackNode(frame, single)
    local regions = frame:GetNumRegions()
    local isSecret = issecretvalue
    local readable = not (isSecret ~= nil and isSecret(regions)) and type(regions) == "number"
    local record = readable and nodeFontStrings[frame]
    if readable and regions == 0 then
        if record then nodeFontStrings[frame] = nil end
        return 0
    end
    if record and record.regions == regions then
        if #record == 0 then return 0 end
        if single then RefreshDesiredColor() end
        local count = 0
        for index = 1, #record do
            if ApplyObject(record[index], BlizzardYellow.directStates) then count = count + 1 end
        end
        return count
    end
    if Safety.Read(frame, "GetObjectType") == "SimpleHTML" then return 0 end
    if single then RefreshDesiredColor() end
    if not readable then
        nodeFontStrings[frame] = nil
        return TrackRegions(nil, frame:GetRegions())
    end
    if record then
        for index = #record, 1, -1 do record[index] = nil end
    else
        record = {}
        nodeFontStrings[frame] = record
    end
    record.regions = regions
    return TrackRegions(record, frame:GetRegions())
end

-- Recolor only FontStrings already reached through a known Blizzard adapter.
-- This intentionally avoids global frame enumeration and never walks unrelated
-- addon globals. GenericWindows and Surface call this on bounded/exact targets,
-- including pooled ScrollBox rows when Blizzard initializes them. A frame that
-- reports its region count revisits only its recorded FontStrings (TrackNode).
function BlizzardYellow.TrackFrame(frame)
    if not CanTrack(frame) or type(frame.GetRegions) ~= "function" then return 0 end
    -- Most nodes have no text. Resolve the palette only for a new set or
    -- an existing label. A window toggle must still restore old ownership.
    if Safety.ReadableMethod(frame, "GetNumRegions") then
        if nativeWindows == (NS.DB.blizzardWindowsEnabled ~= false) then return TrackNode(frame, true) end
        RefreshDesiredColor()
        return TrackNode(frame)
    end
    RefreshDesiredColor()
    return TrackRegions(nil, frame:GetRegions())
end

-- TrackFrame over frames[1..count] (a pooled row's subtree): the enable and
-- configured color are read once for the whole list; each text keeps its guard.
function BlizzardYellow.TrackFrames(frames, count)
    if not (NS.DB and NS.DB.enabled) then return 0 end
    RefreshDesiredColor()
    local tracked = 0
    for index = 1, count do
        local frame = frames[index]
        if Safety.Public(frame) and type(frame) == "table" and not IsForbidden(frame)
            and type(frame.GetRegions) == "function" then
            tracked = tracked + TrackNode(frame)
        end
    end
    return tracked
end

local knownSeen = false

local function TrackOneKnownRegion(region, Public, text, _, _, count)
    if Public(region) then
        if region == text then knownSeen = true end
        if IsFontString(region) and ApplyKnownNativeObject(region) then return count + 1, false end
    end
    return count, false
end

-- Returns the number recolored and whether text was one of the regions.
local function TrackKnownRegions(text, ...)
    local previous = knownSeen
    knownSeen = false
    local count = Safety.ReduceArgs(TrackOneKnownRegion, Safety.Public, text, nil, nil, 0, ...)
    local seen = knownSeen
    knownSeen = previous
    return count, seen
end

local function TrackKnownFrame(frame)
    if not CanTrack(frame) then return 0 end
    RefreshDesiredColor()
    -- Text is usually one of the regions, but a template may parent its
    -- label to a child frame. It is visited once either way.
    local rawText = frame.Text
    local text = Safety.Public(rawText) and rawText or nil
    local count, textSeen = 0, false
    local getRegions = Safety.ReadableMethod(frame, "GetRegions")
    if getRegions then
        count, textSeen = TrackKnownRegions(text, getRegions(frame))
    end
    if not textSeen and text ~= nil and IsFontString(text) and ApplyKnownNativeObject(text) then
        count = count + 1
    end
    return count
end

-- These two entry points are intentionally narrow: only a verified modern
-- DropdownButton selection label and a selected MenuTemplate row may opt into
-- the known-native path above.
function BlizzardYellow.TrackDropdown(button)
    if Safety.Read(button, "IsEnabled") == false then return 0 end
    return TrackKnownFrame(button)
end

function BlizzardYellow.TrackMenuSelection(row)
    local description = Safety.Read(row, "GetElementDescription")
    if type(description) ~= "table" or Safety.Read(description, "IsSelected") ~= true
        or Safety.Read(description, "IsEnabled") == false then
        return 0
    end
    return TrackKnownFrame(row)
end

local function DeferLabel(root, label)
    local bucket = deferredLabels[root]
    if not bucket then
        bucket = setmetatable({}, { __mode = "k" })
        deferredLabels[root] = bucket
    end
    bucket[label] = true
end

function BlizzardYellow.Apply()
    if not NS.DB then return false, "uninitialized" end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("blizzard-yellow:apply", BlizzardYellow.Apply)
        return false, "combat"
    end
    if not NS.DB.enabled then return BlizzardYellow.Restore() end

    RefreshDesiredColor()
    local names = NS.BlizzardFontNames
    local count = 0
    for index = 1, nativeWindows and #names or 0 do
        local object = CatalogFont(names[index])
        if object and ApplyObject(object, BlizzardYellow.states) then
            count = count + 1
        end
    end
    local directCount = 0
    local closedRoot = NS.Registry.ClosedWindowRoot
    local known = closedRoot and NS.Registry.ClosedCache() or nil
    for object in pairs(BlizzardYellow.directStates) do
        local root = closedRoot and closedRoot(object, known) or nil
        if root then
            DeferLabel(root, object)
        elseif ApplyObject(object, BlizzardYellow.directStates) then
            directCount = directCount + 1
        end
    end
    BlizzardYellow.appliedCount = count
    BlizzardYellow.directCount = CountStates(BlizzardYellow.directStates)
    return true, count + directCount
end

-- Settings writes arrive once per slider tick or colour-picker move; the
-- full font pass they need runs once on the next frame (Registry.QueueJob).
local function ApplyQueued() BlizzardYellow.Apply() end

-- A picker can report dozens of changes before the next frame. Touch
-- only the roles edited in that frame, even when Reset batches several.
local pendingRoles = {}
local function RefreshBody()
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("blizzard-text:apply", RefreshBody)
        return
    end
    if NS.DB and NS.DB.enabled and NS.DB.blizzardWindowsEnabled ~= false then
        local closedRoot = NS.Registry.ClosedWindowRoot
        local known = closedRoot and NS.Registry.ClosedCache() or nil
        for label, state in pairs(BlizzardYellow.directStates) do
            if pendingRoles[state.role] then
                local root = closedRoot and closedRoot(label, known) or nil
                if root then
                    DeferLabel(root, label)
                else
                    ApplyObject(label, BlizzardYellow.directStates)
                end
            end
        end
    end
    pendingRoles.text, pendingRoles.title, pendingRoles.disabled = nil, nil, nil
end

-- A label created after its GameFontNormal was painted already inherits
-- the chosen gold color. It needs no write, but the editor should still
-- mark it. Only inspect the cached labels of visible skinned nodes.
local function VisitInherited(visit)
    for frame, record in pairs(nodeFontStrings) do
        if #record > 0 and Safety.CanAccessFrame(frame) and Safety.Read(frame, "IsVisible") then
            for i = 1, #record do
                local label = record[i]
                if not BlizzardYellow.directStates[label] and not NS.AdapterKit.textOwners[label]
                    and not NS.QuestText.colors[label] and Safety.CanAccessFrame(label) then
                    local font = Safety.Read(label, "GetFontObject")
                    local state = font and BlizzardYellow.states[font]
                    if state then
                        local r, g, b, a = ReadTextColor(label)
                        if r and ColorMatches(state.applied, r, g, b, a, COLOR_OWN) then visit(label, "text") end
                    end
                end
            end
        end
    end
end

function BlizzardYellow.VisitColor(key, visit)
    if key == "blizzardYellow" and nativeWindows then VisitInherited(visit) end
    for label, state in pairs(BlizzardYellow.directStates) do
        local owner = NS.AdapterKit.textOwners[label]
        if (state.role or "blizzardYellow") == key and (not owner or owner == state) and not NS.QuestText.colors[label]
            and Safety.CanAccessFrame(label) and Safety.Read(label, "IsVisible") then
            local r, g, b, a = ReadTextColor(label)
            if r and ColorMatches(state.applied, r, g, b, a, COLOR_OWN)
                and (state.settings or key ~= "text" or IsBodyLabel(label, state)) then visit(label, "text") end
        end
    end
end

function BlizzardYellow:OnThemeChanged(domain, key)
    if domain == "color" and (key == "text" or key == "title" or key == "disabled") then
        pendingRoles[key] = true
        return NS.Registry.QueueJob(RefreshBody)
    end
    if domain == "color" and key ~= "blizzardYellow" then return end
    if domain ~= "color" and domain ~= "theme" and domain ~= "profile" then return end
    NS.Registry.QueueJob(ApplyQueued)
end

function BlizzardYellow.GetStatus()
    -- This is diagnostic bookkeeping, not rendering work. Count only when
    -- requested, including keys collected since the last frame was styled.
    BlizzardYellow.directCount = CountStates(BlizzardYellow.directStates)
    return {
        applied = BlizzardYellow.appliedCount,
        direct = BlizzardYellow.directCount,
        source = false,
    }
end

NS.Registry.AddListener(BlizzardYellow, BlizzardYellow.OnThemeChanged)
if NS.Registry.RegisterRootFlush then NS.Registry.RegisterRootFlush(FlushClosedRoot) end

return BlizzardYellow
