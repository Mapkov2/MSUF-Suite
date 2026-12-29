local _, Suite = ...
local Bridge = Suite.HostBridge
local EMPTY = {}

-- Read host exports at use time: group and optional Suite movers register
-- after login too. Older hosts keep their exports on the namespace itself.
local function Exports()
    local host = Bridge.Namespace()
    return host and (host.PublicGlobals or host) or EMPTY
end

-- A unit's normal painted border is a stable, lazily built frame. The
-- owner validates its frame and handles disabled or nonrectangular styles.
-- Older hosts expose only the unit root.
function Bridge.UnitFrameOutlineBounds(frame)
    local host = Bridge.Namespace()
    local uf = host and host.UF
    if uf and uf.GetNormalOutlineBounds and Suite.Safety.Field(frame, "MSUFSpec") then
        return uf.GetNormalOutlineBounds(frame)
    end
end

-- UIParent children use the same physical step as the host's screen-space
-- frame outlines. CDM asks only on a cold scale-cache miss.
function Bridge.ScreenPixelUnit()
    local host = Bridge.Namespace()
    local uf = host and host.UF
    if not (uf and uf.GetScreenPixelSize) then return end
    local pixel = uf.GetScreenPixelSize()
    local scale = UIParent:GetEffectiveScale()
    if Suite.Finite(pixel) and pixel > 0 and Suite.Finite(scale) and scale > 0 then return pixel / scale end
end

local function Registry()
    local em = Exports().MSUF_EM2
    return em and em.Registry
end

function Bridge.EditAnchorElements()
    local registry = Registry()
    return registry and registry.All and registry.All() or EMPTY
end

function Bridge.WatchEditAnchors(owner, callback)
    local registry = Registry()
    if not registry then return end
    if callback and registry.RegisterChangeListener then registry.RegisterChangeListener(owner, callback)
    elseif not callback and registry.UnregisterChangeListener then registry.UnregisterChangeListener(owner) end
end

function Bridge.EditChoiceControls()
    local api = Exports().MSUF_EditModeAPI
    local capabilities = api and api.GetCapabilities and api.GetCapabilities()
    return capabilities and capabilities.choiceControls == true
end

-- Options can choose an attachment even when every runtime module is off.
-- Keys stay stable when custom CDM bars register or change their names.
function Bridge.EditAnchorChoices(exclude, allowed)
    local tr = Suite.Text
    local values = { { value = "", text = tr("Screen") } }
    for key, element in pairs(Bridge.EditAnchorElements()) do
        if key ~= exclude and (not allowed or allowed(key)) then
            local group = element.externalPublicElement and element.group
            values[#values + 1] = { value = key,
                text = tr("%s: %s"):format(group and tr(group) or "MSUF", tr(element.label or key)) }
        end
    end
    table.sort(values, function(a, b)
        if a.value == "" or b.value == "" then return a.value == "" and b.value ~= "" end
        return a.text < b.text
    end)
    return values
end

-- The host owns the runtime readers, safety checks and screen-space probes.
-- Older hosts retain the original screen and numeric docking modes.
function Bridge.FrameAnchors()
    local registry = Registry()
    if registry and registry.AnchorParent and registry.IsAnchorTarget
        and registry.HasAnchors and registry.RefreshAnchor then return registry end
end

function Bridge.FrameAnchorChoices(exclude, selected, dock)
    local registry = Bridge.FrameAnchors()
    local values = Bridge.EditAnchorChoices(exclude, registry.IsAnchorTarget)
    if dock then
        values[1].value = 1
        table.insert(values, 2, { value = 2, text = Suite.Text(dock) })
    end
    for _, row in ipairs(values) do if row.value == selected then return values end end
    values[#values + 1] = { value = selected, text = Suite.Text("Unavailable"), disabled = true }
    return values
end

-- Chat and the damage meter keep their numeric keys for older profiles.
-- Changing modes is one write, including undo and reset.
function Bridge.FrameAnchorSetting(row, id, key, exclude, get, set, setMany, dock)
    row.get = function()
        local value = get(id, key)
        if dock then
            local mode = get(id, "anchorTarget")
            if mode == 2 or not value or value == "" then return mode end
        end
        return value or ""
    end
    row.values = function() return Bridge.FrameAnchorChoices(exclude, row.get(), dock) end
    row.set = function(value)
        if dock then
            local keyValue = type(value) == "string" and value or ""
            return setMany(id, { [key] = keyValue, anchorTarget = value == 2 and 2 or 1 })
        end
        return set(id, key, value)
    end
end
