local _, Suite = ...
local HostBridge = Suite.HostBridge
-- The MSUF globals that Suite addons read outside the bridge files, each named
-- once here (docs/ARCHITECTURE.md, Ownership: new host callers belong to the
-- bridge). A getter reads the same global as its callers did, at call time, so
-- every host version keeps its behavior; nil means this host does not publish
-- it. suite_host_globals_contract.py keeps new direct reads out of the addons.

-- MSUF's profile string codec: decode, encode. Older hosts may lack either.
function HostBridge.CompactCodec()
    return _G.MSUF_TryDecodeCompactString, _G.MSUF_EncodeCompactTable
end

-- Core starts a new history before the Suite follows a profile change.
-- Refresh the baseline once the matching modules and skin have committed.
function HostBridge.RestartHistory()
    local host = HostBridge.Namespace()
    local history = host and host.History
    local clear = history and history.ClearHistory
    if clear then clear() end
end

-- MSUF's edit mode element API.
function HostBridge.EditModeAPI()
    return _G.MSUF_EditModeAPI
end

-- Whether one Shift-click group of MSUF's edit mode moves both elements of owner. Older hosts have no groups.
function HostBridge.EditElementsGrouped(owner, first, second)
    local em = _G.MSUF_EM2
    local movers = em and em.Movers
    if not (movers and movers.GroupOf) then return false end
    local prefix = "external:" .. owner:lower() .. ":"
    local group = movers.GroupOf(prefix .. first:lower())
    return group ~= nil and group[prefix .. second:lower()] == true
end

-- MSUF's target unit frame.
function HostBridge.TargetUnitFrame()
    return _G.MSUF_target
end

-- MSUF's built-in status bar textures, by name.
function HostBridge.BuiltinBarTextures()
    return _G.MSUF_BUILTIN_BAR_TEXTURES
end
