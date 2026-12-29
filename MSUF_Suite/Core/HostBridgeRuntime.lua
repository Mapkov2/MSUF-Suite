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

-- GetDetection can settle an uninitialized host. Only read it on hosts that
-- supply the factory contract, after their SavedVariables have settled.
function HostBridge.HadSavedSettings()
    local host = HostBridge.Namespace()
    if not HostBridge.FactoryLink(host) then return end
    local lifecycle = host.Lifecycle
    if not lifecycle or not (lifecycle.Bound or lifecycle.Phase == "waiting_for_identity") then return end
    local first = host.FirstLoad6
    if first and first.GetDetection then return first:GetDetection().hadSavedState end
end

-- Older hosts may publish neither a lifecycle nor an active profile name.
function HostBridge.ProfileBindingFailed()
    local host = HostBridge.Namespace()
    local lifecycle = host and host.Lifecycle
    return lifecycle and lifecycle.Phase == "failed"
end

function HostBridge.RegisterFactoryLayout(first)
    local link = HostBridge.FactoryLink(HostBridge.Namespace())
    if link then link.RegisterFactoryLayout(Suite.InstallerProfiles.FitNewProfile, first) end
end

function HostBridge.HasScopedFrameFonts()
    local host = HostBridge.Namespace()
    return host and host.UF and host.UF.FontKeyOwned ~= nil
end

-- Older hosts have no setup sounds. Core owns the once-per-reload greeting (no cue) and the player's mute setting.
function HostBridge.PlaySetupSound(cue)
    local host = HostBridge.Namespace()
    local api = host and host.HostAPI
    if api and api.PlaySetupSound then api.PlaySetupSound(cue) end
end

-- Core starts a new history before the Suite follows a profile change.
-- Refresh the baseline once the matching modules and skin have committed.
function HostBridge.RestartHistory()
    local host = HostBridge.Namespace()
    local history = host and host.History
    local clear = history and history.ClearHistory
    if clear then clear() end
end

-- MSUF's saved profile sync groups in place (MSUF_ProfileSync.lua), for a setting that got a new name.
function HostBridge.ProfileSyncGroups()
    local root = HostBridge.FrameStore()
    local global = type(root) == "table" and root.global
    local groups = type(global) == "table" and global.profileSyncGroups
    return type(groups) == "table" and groups or {}
end

-- Early 8.0 stores the equipped entry index above 16 match bits. Older
-- hosts report only the matches, which cannot identify an equipment choice.
local function LegacyEquipmentVariant(variants)
    if not variants or not variants.ApplyEquipmentVariant or not variants.MatchSignature then return end
    local db = HostBridge.CurrentFrameProfile()
    local schema = type(db) == "table" and db.profileVariants
    local entries = type(schema) == "table" and schema.entries
    if type(entries) ~= "table" or #entries == 0 or #entries > 16 then return end
    local index = math.floor(variants.MatchSignature(db) / 65536)
    local entry = index > 0 and entries[index]
    if type(entry) == "table" then return entry.name end
end

-- A legacy host clears setup and variant choices on every switch.
-- Only restore those after it has rebound the original name.
function HostBridge.CaptureFrameSelection(name, target)
    local _, variants, _, runtime = HostBridge.ProfileVariantServices()
    if runtime and runtime.CaptureImportSelection then return runtime.CaptureImportSelection(target) end
    local host = HostBridge.Namespace()
    local key = host and host.GetCharacterProfileKey and host.GetCharacterProfileKey()
    local chars = key and HostBridge.CharacterBindings()
    local char = chars and chars[key]
    local setup = type(char) == "table" and char.pendingFrameSetup
    local manual = variants and variants.GetManual and variants.GetManual()
    local equipped = not manual and LegacyEquipmentVariant(variants)
    return name, function()
        local ok, why = HostBridge.Profiles.SwitchProfile(name)
        if not ok or HostBridge.ActiveFrameProfileName() ~= name then return false, why end
        if type(char) == "table" and chars[key] == char then char.pendingFrameSetup = setup end
        if equipped then return variants.ApplyEquipmentVariant(equipped) end
        if manual and variants.GetManual() ~= manual then
            if not variants.SetManual(manual) then return false end
            variants.RequestApply("PROFILE_VARIANT_MANUAL", true)
        end
        return true
    end
end

-- MSUF's edit mode element API.
function HostBridge.EditModeAPI()
    return _G.MSUF_EditModeAPI
end

local function EditMode() return _G.MSUF_EM2 end

-- Runs write, which changes layout state no registered element covers, as one undo step of the open edit mode or
-- menu session ("Move frame: <name>"; action is one of MSUF's: Move, Change, Reset). Without a session it only runs.
function HostBridge.EditModeStep(name, action, write)
    local em = EditMode()
    local undo = em and em.Undo
    local open = undo and not Suite.InCombat() and undo.BeginChange("external", name, action)
    write()
    if open then undo.CommitChange() end
end

-- Whether one Shift-click group of MSUF's edit mode moves both elements of owner. Older hosts have no groups.
function HostBridge.EditElementsGrouped(owner, first, second)
    local em = EditMode()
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
    local host = HostBridge.Namespace()
    local public = host and host.PublicGlobals
    return public and public.MSUF_BUILTIN_BAR_TEXTURES or _G.MSUF_BUILTIN_BAR_TEXTURES
end

function HostBridge.ClassVisual(class, pack)
    if pack ~= "RONDO_COLOR" and pack ~= "RONDO_WOW" then return end
    local host = HostBridge.Namespace()
    local media = host and host.PortraitMedia
    if not (media and media.ResolveClassPortrait) then return end
    local visual = media.ResolveClassPortrait(class, pack)
    if visual and not visual.atlas then return visual end
end

function HostBridge.ClassPack()
    local db = HostBridge.CurrentFrameProfile()
    return db and db.player and db.player.portraitClassStyle
end

function HostBridge.ClassTag(class, size, pack)
    local visual = HostBridge.ClassVisual(class, pack)
    if visual then return "|T" .. visual.texture .. ":" .. size .. ":" .. size .. "|t" end
end
