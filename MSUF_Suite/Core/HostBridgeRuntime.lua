local _, Suite = ...
local HostBridge = Suite.HostBridge
-- The MSUF globals that Suite addons read outside the bridge files, each named
-- once here (docs/ARCHITECTURE.md, Ownership: new host callers belong to the
-- bridge). A getter reads the same global as its callers did, at call time, so
-- every host version keeps its behavior; nil means this host does not publish
-- it. suite_host_globals_contract.py keeps new direct reads out of the addons.

-- Changes whenever MSUF applies its fonts again.
function HostBridge.FontApplyEpoch()
    return _G.MSUF_FontApplyEpoch
end

-- MSUF's profile string codec: decode, encode. Older hosts may lack either.
function HostBridge.CompactCodec()
    return _G.MSUF_TryDecodeCompactString, _G.MSUF_EncodeCompactTable
end

-- MSUF's edit mode element API.
function HostBridge.EditModeAPI()
    return _G.MSUF_EditModeAPI
end

-- MSUF's target unit frame.
function HostBridge.TargetUnitFrame()
    return _G.MSUF_target
end

-- MSUF's built-in status bar textures, by name.
function HostBridge.BuiltinBarTextures()
    return _G.MSUF_BUILTIN_BAR_TEXTURES
end
