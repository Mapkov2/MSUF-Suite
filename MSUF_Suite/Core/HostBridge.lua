local _, Suite = ...
local HostBridge = {}
Suite.HostBridge = HostBridge

local HOST_API_VERSION = 1
local coreAPI

-- Catalog and factory preview need the live namespace when a host publishes its exports late.
local function HostNamespace() return _G.MSUF_NS end
HostBridge.Namespace = HostNamespace

local function HostTable()
    local api = _G.MSUF_HostAPI
    if type(api) == "table" then return api end
    return nil
end

-- Older hosts can publish only part of a feature, such as LOCALE without GetEffectiveLocale.
local function HostMethod(api, name)
    return api and type(api[name]) == "function"
end

-- Older hosts may expose SuiteLink without supporting first-run frame placement.
function HostBridge.FactoryLink(host)
    local link = host and host.SuiteLink
    if HostMethod(link, "RegisterFactoryLayout") then return link end
end

function HostBridge.EffectiveLocale()
    local host = HostBridge.Namespace()
    if not host then return end
    return HostMethod(host, "GetEffectiveLocale") and host.GetEffectiveLocale() or host.LOCALE
end

local function CoreAPI()
    if not coreAPI then
        local api = HostTable()
        if api and type(api.version) == "number" and api.version >= HOST_API_VERSION
            and HostMethod(api, "ApplyUIScaleProfile") and HostMethod(api, "SetResourceStack") then
            coreAPI = api
        end
    end
    return coreAPI
end
HostBridge.CoreAPI = CoreAPI

-- Read the current host font on demand. A missing font leaves each skin's saved face intact.
function HostBridge.HostFontPath()
    local getter = _G.MSUF_GetFontPath
    if type(getter) ~= "function" then return nil end
    local path = getter()
    return Suite.Public(path) and type(path) == "string" and path ~= "" and path or nil
end

function HostBridge.HasCoreAPI() return CoreAPI() ~= nil end

function HostBridge.CastEnhancements()
    local api = CoreAPI()
    if api and HostMethod(api, "PartyCastAnchor") and HostMethod(api, "SetPlayerSpellCastColors") then return api end
end

function HostBridge.HasTargetHealthAnchor()
    local api = CoreAPI()
    return api and HostMethod(api, "TargetHealthAnchor") or false
end

function HostBridge.TargetHealthAnchor()
    local api = CoreAPI()
    if api and api.TargetHealthAnchor then return api.TargetHealthAnchor() end
end

function HostBridge.UnitFrameTooltipAPI()
    local api = CoreAPI()
    if api and HostMethod(api, "GetUnitFrameTooltipSetting")
        and HostMethod(api, "SetUnitFrameTooltipSetting") then return api end
end

-- Only new PTR hosts own a second native unit tooltip. Older hosts use GameTooltip.
local nativeUnitTooltip
function HostBridge.UnitFrameNativeTooltip()
    if not nativeUnitTooltip then
        local api = HostBridge.UnitFrameTooltipAPI()
        if HostMethod(api, "GetNativeUnitFrameTooltip") then
            nativeUnitTooltip = api.GetNativeUnitFrameTooltip()
        end
    end
    return nativeUnitTooltip
end

function HostBridge.SetUnitFrameTooltipPanelStyler(styler)
    local api = CoreAPI()
    if api and HostMethod(api, "SetUnitFrameTooltipPanelStyler") then
        return api.SetUnitFrameTooltipPanelStyler(styler)
    end
    return HostBridge.SetLegacyUnitFrameTooltipPanelStyler(styler)
end

-- MSUF Auras3 marks each Blizzard aura-container button it manages with this
-- raw field. HasAnyForbiddenAspects can raise "forbidden object" on such a
-- native button from addon code, so only the raw marker is read and nothing
-- is called. An unreadable marker counts as managed; a false or missing one
-- is not. Internal to the Suite's own addons (the skin's button adoption).
function HostBridge.ManagesAuraButton(frame)
    local managed = rawget(frame, "_msufA3ManagedAuraButton")
    if not Suite.Public(managed) then return true end
    return managed and true or false
end

function HostBridge.CharacterBindings()
    local db = _G.MSUF_GlobalDB
    return type(db) == "table" and type(db.char) == "table" and db.char or nil
end
-- Include characters without spec bindings without guessing their class or spec.
function HostBridge.ProfileCharacters(profile)
    local chars, rows = HostBridge.CharacterBindings(), {}
    if not chars then return rows end
    for name, entry in pairs(chars) do
        if type(name) == "string" and #name <= 160 and type(entry) == "table" then
            local any = false
            if type(entry.specProfileMap) == "table" then
                for spec, assigned in pairs(entry.specProfileMap) do
                    if assigned == profile and type(spec) == "number" and spec > 0 and spec < 100000 then
                        rows[#rows + 1] = { name = name, spec = spec }
                        any = true
                    end
                end
            end
            if not any and entry.activeProfile == profile then rows[#rows + 1] = { name = name } end
        end
    end
    table.sort(rows, function(a, b)
        if a.name == b.name then return (a.spec or 0) < (b.spec or 0) end
        return a.name < b.name
    end)
    return rows
end

------------------------------------------------------------------ interrupt readiness
-- MSUF's interrupt-ready engine for the nameplate castbars: MSUF.KickReady
-- (Classic MSUF's Castbars/MSUF_InterruptReady.lua), which hosts from
-- 2026-10-07 hand out through MSUF_HostAPI.GetKickReady() without a version
-- change. nil on older hosts and on Main MSUF: the nameplates then show no
-- readiness. Resolved at the first use, like the core API.
local KICK_READY_VERSION = 1
local kickResolved, kickReady = false, nil

function HostBridge.KickReady()
    if not kickResolved then
        kickResolved = true
        local api = HostTable()
        local get = api and api.GetKickReady
        local engine = get and get() or nil
        if type(engine) == "table" and type(engine.version) == "number" and engine.version >= KICK_READY_VERSION then
            kickReady = engine
        end
    end
    return kickReady
end

-- Optional on older hosts; nameplate colors remain independently available.
local nameFormatterResolved, nameFormatter = false, nil
function HostBridge.NameFormatter()
    if not nameFormatterResolved then
        nameFormatterResolved = true
        local api = HostTable()
        local get = api and api.GetNameFormatter
        local provider = get and get() or nil
        if type(provider) == "table" and provider.version == 1 then nameFormatter = provider end
    end
    return nameFormatter
end

------------------------------------------------------------------ icon skins
-- The cooldown manager and action bars resolve MSUF_HostAPI.GetIconSkins() on first use.
-- MSUF 7.0 publishes this v1 interface in Auras3/MSUF_Auras3_IconSkins_Host.lua
-- (see the icon skin addendum in HOST_API_SPEC.md). Older hosts keep the Suite's own border.
-- DEFAULT follows the host default, CUSTOM disables the skin, and a skin ID selects it directly.
-- Compile each look once per choice until the host reports a new default. The host defers combat edits
-- until combat ends, and Suite choices also change only out of combat. Icons created during
-- combat, even after a reload, therefore match the others.
local ICON_SKINS_VERSION = 1
local SQUARE = "RECTANGLE"
local skinsResolved, iconSkins = false, nil
local skinLooks = { [SQUARE] = {} } -- icon shape -> choice -> look, or false for no skin
local variantSkinLooks = {}         -- same cache for fixed shapes that accept alternate art
local strengthLooks = setmetatable({}, { __mode = "k" }) -- compiled look -> strength variants
local skinWatchers = {}   -- module id -> true while it draws skins
local skinHooks = {}      -- key -> fn, run before the watchers refresh
local refreshed = {}      -- module id -> true when a hook refreshed it already

local function IconSkinsChanged(reason)
    for _, looks in pairs(skinLooks) do
        for choice in pairs(looks) do looks[choice] = nil end
    end
    for shape in pairs(variantSkinLooks) do variantSkinLooks[shape] = nil end
    -- Settings that wait for MSUF's new default (Register.lua: shapes the
    -- Icon Skins page set for it) are written first, so each module
    -- refreshes once, with the new look and its shape; a hook names the
    -- modules its writes refreshed in `refreshed`.
    for look in pairs(strengthLooks) do strengthLooks[look] = nil end
    for id in pairs(refreshed) do refreshed[id] = nil end
    for _, fn in pairs(skinHooks) do fn(refreshed, reason) end
    -- Suite.Suite: the module controller (Core/Suite.lua); out of combat here.
    for id in pairs(skinWatchers) do
        if not refreshed[id] then Suite.Suite.Apply(id) end
    end
end

function HostBridge.IconSkins()
    if not skinsResolved then
        skinsResolved = true
        local api = HostTable()
        local get = api and api.GetIconSkins
        local skins = get and get() or nil
        if type(skins) == "table" and type(skins.version) == "number" and skins.version >= ICON_SKINS_VERSION then
            iconSkins = skins
            skins.Subscribe("MSUF_Suite", IconSkinsChanged)
        end
    end
    return iconSkins
end

-- The look of a choice for icons of `shape` (square when nil; "CIRCLE" for
-- round action buttons), or nil when no skin draws: an older host, CUSTOM,
-- an unknown id or a skin made for another shape. Equal looks are the same
-- table until MSUF reports a change.
local function StrengthLook(skins, look, strength)
    if not look or not skins.WithGlossStrength then return nil end
    local variants = strengthLooks[look]
    if not variants then variants = {} strengthLooks[look] = variants end
    local adjusted = variants[strength]
    if adjusted == nil then
        adjusted = skins.WithGlossStrength(look, strength) or false
        variants[strength] = adjusted
    end
    return adjusted or nil
end

-- Optional current-host artwork; older hosts keep their existing appearance.
function HostBridge.GlossTexture()
    local skins = HostBridge.IconSkins()
    return skins and skins.GlossTexture and skins.GlossTexture() or nil
end

function HostBridge.FitsIconSkin(shape)
    local family = shape and shape:sub(1, 7)
    return family == "ROUNDED" or family == "SLANTED"
end

function HostBridge.IconSkinLook(choice, shape, strength, allowVariant, surface)
    local skins = HostBridge.IconSkins()
    if not skins then return nil end
    if choice == nil then choice = skins.DEFAULT end
    shape = shape or SQUARE
    local cache = allowVariant and variantSkinLooks or skinLooks
    local key = surface or shape
    local looks = cache[key]
    if not looks then
        looks = {}
        cache[key] = looks
    end
    local look = looks[choice]
    if look == nil then
        look = skins.Compile(choice, shape, allowVariant or HostBridge.FitsIconSkin(shape), surface) or false
        looks[choice] = look
    end
    if strength ~= nil then return StrengthLook(skins, look, strength) end
    return look or nil
end

local PLAYER_AURA_FALLBACK = "FRAME_BEVEL"

-- An enabled native aura renderer needs a compatible look even when the profile
-- has no usable global default. Explicit choices, including CUSTOM, stay
-- separate from the inheritance fallback. The second value describes the
-- choice in the host's Icon Skins menu.
function HostBridge.PlayerAuraSkin(choice, shape)
    local look = HostBridge.IconSkinLook(choice, shape)
    if look or choice ~= nil and choice ~= "DEFAULT" then return look, choice end
    local fallback = HostBridge.IconSkinLook(PLAYER_AURA_FALLBACK, shape)
    if fallback then return fallback, PLAYER_AURA_FALLBACK end
    return nil, choice
end

-- Draws `look` on `owner` around `anchor` (see the interface); a nil look
-- hides an earlier one. clip: only the parts over the anchor draw (a look
-- over an icon that already shows it there). Returns whether a skin draws
-- the icon's look.
function HostBridge.PaintIconSkin(owner, look, width, height, anchor, clip)
    local skins = HostBridge.IconSkins()
    if not skins then return false end
    return skins.Paint(owner, look, width, height, anchor, clip) == true
end

-- How far a look's frame reaches past an icon of that size on each side
-- (x, y); 0, 0 for no look or a host without it.
function HostBridge.IconSkinOutset(look, width, height)
    local skins = look and HostBridge.IconSkins()
    if not (skins and skins.Outset) then return 0, 0 end
    return skins.Outset(look, width, height)
end

-- The icon shape a picked skin is made for, as MSUF's Icon Skins page
-- matches it, and the skin id it resolved (DEFAULT: the default skin); nil
-- for no skin, or on a host without icon skins.
function HostBridge.IconSkinShape(choice)
    local skins = HostBridge.IconSkins()
    if not (skins and skins.ShapeOf) then return nil end
    return skins.ShapeOf(choice)
end

-- MSUF's icon shapes (the same interface): `shape` is MSUF's id
-- (NS.IconShapeIds). Masks the textures in `...` and the regions of each
-- cooldown in `cooldowns` over `anchor`, and gives the cooldowns the shape's
-- swipe; returns the shape drawn ("RECTANGLE" on a host without shapes).
function HostBridge.ApplyIconShape(owner, shape, anchor, cooldowns, ...)
    local skins = HostBridge.IconSkins()
    if not (skins and skins.ApplyShape) then return SQUARE end
    return skins.ApplyShape(owner, shape, anchor, cooldowns, ...)
end

-- Ring and silhouette textures of a shape for the Suite's own shaped art,
-- and whether the ring only works behind the icon; nil without shapes.
function HostBridge.IconShapeArt(shape)
    local skins = HostBridge.IconSkins()
    if not (skins and skins.ShapeArt) then return nil end
    return skins.ShapeArt(shape)
end

-- A module that draws skins refreshes when MSUF's default skin changed.
function HostBridge.WatchIconSkins(id, on)
    skinWatchers[id] = on == true or nil
end

-- fn(refreshed, reason) runs when MSUF reports a new default skin (reason:
-- "apply", "combat" or "profile"), before the modules refresh (out of
-- combat: MSUF reports only then); it sets refreshed[id] for each module
-- its own writes refreshed. One per key.
function HostBridge.OnIconSkinsChanged(key, fn)
    skinHooks[key] = fn
end

------------------------------------------------------------------ target DoT suggestions
-- Read the host's curated aura IDs without sharing its mutable data or
-- changing the unit-frame DoT selection. Older hosts can omit this catalog.
function HostBridge.TargetDotCatalog(class)
    local host = HostNamespace()
    local auras = type(host) == "table" and host.MSUF_Auras3
    local data = type(auras) == "table" and auras.TargetDotData
    local source = type(data) == "table" and data[class]
    local out = {}
    if type(source) ~= "table" then return out end
    for i = 1, math.min(#source, 64) do
        local row = source[i]
        local id = type(row) == "table" and row[1]
        if Suite.Public(id) and type(id) == "number" and id > 0 and id < 2147483648 and id == math.floor(id) then
            out[#out + 1] = { id = id, curated = true }
        end
    end
    return out
end

-- Forever's ranks share a tracked row. Resolve the host's aliases while
-- compiling settings and leave its cached list read-only.
function HostBridge.ForeverAuraAliases(id)
    local host = HostNamespace()
    local auras = type(host) == "table" and host.MSUF_Auras3
    if not auras or type(auras.CompileCustomAuraAliases) ~= "function" then return end
    auras.CompileCustomAuraAliases({ [id] = true })
    return auras.AuraSpellIDAliases and auras.AuraSpellIDAliases[id]
end

------------------------------------------------------------------ resource stack
-- The legacy path: the class resource and the detached player power bar
-- stack on the cooldown manager, as MSUF's own settings, then MSUF's
-- appliers (each guarded: older MSUF builds lack some of them).
local function LegacyCooldownStack()
    local db = _G.MSUF_DB
    local bars, player = db.bars, db.player
    bars.showClassPower = true
    bars.classPowerAnchorToCooldown = true
    bars.classPowerCooldownTopAnchor = true
    bars.classPowerWidthMode = "cooldown"
    bars.detachedPowerBarWidthMode = "cooldown"
    bars.classPowerOffsetX, bars.classPowerOffsetY = 0, 0
    player.showPowerBar = true
    player.powerBarDetached = true
    player.detachedPowerBarAnchorToClassPower = true
    player.detachedPowerBarSyncClassPower = true
    player.detachedPowerBarAnchorMode = "CENTER"
    player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 0, -4
    if type(_G.MSUF_EnsureCooldownWidthObservers) == "function" then
        _G.MSUF_EnsureCooldownWidthObservers()
    end
    if type(_G.MSUF_ApplyPowerBarEmbedLayout_ForUnitKey) == "function" then
        _G.MSUF_ApplyPowerBarEmbedLayout_ForUnitKey("player", true)
    end
    if type(_G.MSUF_ClassPower_Apply) == "function" then
        _G.MSUF_ClassPower_Apply({ playerHP = true })
    end
    if type(_G.MSUF_UFCore_NotifyConfigChanged) == "function" then
        _G.MSUF_UFCore_NotifyConfigChanged("player", false, true, "SuiteResourceStack")
    end
    return true
end

-- mode "cooldown": class resource and power bar on the cooldown manager.
-- Returns whether MSUF's appliers ran: on v1 the host's applied (it writes
-- an incomplete stack, and with force == true also re-applies a complete
-- one); the legacy path always writes and applies, as before. Unknown modes
-- change nothing.
function HostBridge.SetResourceStack(mode, force)
    if mode ~= "cooldown" then return false end
    local api = CoreAPI()
    if api then
        local _, applied = api.SetResourceStack(mode, force)
        return applied == true
    end
    local db = _G.MSUF_DB
    if type(db) ~= "table" or type(db.bars) ~= "table" or type(db.player) ~= "table" then return false end
    return LegacyCooldownStack()
end

------------------------------------------------------------------ page resets
-- handlers (from MSUF_Suite_Options/Menu/Register.lua):
--   pages        { [pageKey] = true } of the Suite pages
--   canReset     fn(key) -> whether the page resets now (addon state)
--   resolveConfirmKey fn(key) -> a stable reset key for the confirmation (optional)
--   warning      fn(key) -> the confirmation text
--   label        fn(key) -> the history label
--   prepare      fn(key) -> whether what the reset needs is there
--   run          fn(key) -> ok: the reset itself (no history, no refresh)
--   finish       fn(key): refresh and feedback after a reset
--   withHistory  fn(label, source, fn) -> ok;  confirm fn(key, text, onAccept)
--   combat       fn() -> whether combat refuses
-- A v1 Menu2 owns confirmation, combat refusal and the history entry.
-- It runs prepare before the snapshot and finish after committing the reset.
-- Older menus get the wrapped equivalents.
local PROVIDER_ID = "msuf-suite"

local function RegisterProvider(M, handlers)
    local run = handlers.run
    M.RegisterPageResetProvider(PROVIDER_ID, {
        pages = handlers.pages,
        canReset = handlers.canReset,
        resolveConfirmKey = handlers.resolveConfirmKey,
        warning = handlers.warning,
        prepare = handlers.prepare,
        reset = function(key) return run(key) == true end,
        finish = handlers.finish,
        historyLabel = handlers.label,
    })
end

local function WrapLegacy(M, handlers)
    if M._msufSuitePageResetsInstalled then return end
    M._msufSuitePageResetsInstalled = true
    local pages = handlers.pages
    local oldHas, oldWarning = M.PageHasReset, M.BuildPageResetWarning
    local oldReset, oldConfirm = M.ResetPageToDefaults, M.ShowPageResetConfirm
    function M.PageHasReset(key)
        if pages[key] then return handlers.canReset(key) end
        return (oldHas and oldHas(key)) or false
    end
    function M.BuildPageResetWarning(key)
        if not pages[key] then return oldWarning and oldWarning(key) end
        return handlers.warning(key)
    end
    function M.ResetPageToDefaults(key)
        if not pages[key] then return oldReset and oldReset(key) or false end
        if not handlers.canReset(key) or handlers.combat() or not handlers.prepare(key) then return false end
        -- An open menu history session retakes its snapshot, so its Undo
        -- also restores what prepare loaded (the dormant Skinning engine);
        -- a host with that history has the function (HOST_API_SPEC E).
        if M.SyncExternalHistoryState then M.SyncExternalHistoryState() end
        local ok = handlers.withHistory(handlers.label(key), "page:reset:" .. tostring(key), function()
            return handlers.run(key) == true
        end)
        if ok then handlers.finish(key) end
        return ok
    end
    function M.ShowPageResetConfirm(key)
        if not pages[key] then return oldConfirm and oldConfirm(key) or false end
        if handlers.resolveConfirmKey then key = handlers.resolveConfirmKey(key) end
        if not pages[key] or not handlers.canReset(key) or handlers.combat() then return false end
        handlers.confirm("page-reset", M.BuildPageResetWarning(key), function() M.ResetPageToDefaults(key) end)
        return true
    end
end

-- Returns "provider" or "legacy".
function HostBridge.RegisterPageResets(M, handlers)
    local mode
    if type(M.HOST_API_VERSION) == "number" and M.HOST_API_VERSION >= HOST_API_VERSION
        and type(M.RegisterPageResetProvider) == "function" then
        RegisterProvider(M, handlers)
        mode = "provider"
    else
        WrapLegacy(M, handlers)
        mode = "legacy"
    end
    if M.RefreshToolbarPageReset then M.RefreshToolbarPageReset() end
    return mode
end

-- Read the same factory the installer applies, using the host's public codec.
-- Cache successful decodes only: a late-loaded older host may publish it later.
local framePreviews = {}
function HostBridge.ReleaseFramePreviews() framePreviews = {} end
function HostBridge.CurrentFramePreview()
    local frames = _G.MSUF_DB
    return type(frames) == "table" and frames or nil
end

function HostBridge.ModernDarkFrameCompact()
    local host = HostNamespace()
    return host and host.MSUF_MODERN_DARK_PROFILE_COMPACT or Suite.Presets.Get("ModernDarkFramesCompact")
end

function HostBridge.FrameEnvelope(compact)
    local decode = _G.MSUF_TryDecodeCompactString
    if type(decode) ~= "function" then return nil end
    local envelope = Suite.Dispatch(decode, compact)
    local host = HostNamespace()
    local policy = host and host.ProfilePolicy
    local full = type(envelope) == "table" and envelope.msuf6
    if policy and type(policy.SelectSupportedDecodedProfile) == "function" then
        local selected = Suite.Dispatch(policy.SelectSupportedDecodedProfile, envelope)
        return selected, full
    end
    -- Older hosts also prefer the full snapshot carried by Wago exports.
    if type(full) == "table" and type(full.payload) == "table" then
        return { addon = envelope.addon, fmt = envelope.fmt, schema = full.schema, auraClient = full.auraClient,
            kind = full.kind or envelope.kind, profile = full.profile or envelope.profile, payload = full.payload }
    end
    return envelope
end

function HostBridge.TransformFrameFactory(compact, transform, options)
    local envelope, full = HostBridge.FrameEnvelope(compact)
    local encode = _G.MSUF_EncodeCompactTable
    if type(envelope) ~= "table" or envelope.kind ~= "all" or type(envelope.payload) ~= "table"
        or type(encode) ~= "function" then return nil end
    local frames = Suite.Dispatch(transform, envelope.payload, options)
    if type(frames) ~= "table" then return nil end
    local copy = {}
    for key, value in pairs(envelope) do copy[key] = value end
    -- Core selects the nested snapshot but validates aura storage against its original client.
    if type(full) == "table" and full.payload == envelope.payload then copy.auraClient = full.auraClient end
    copy.payload = frames
    local encoded = Suite.Dispatch(encode, copy, "MSUF3")
    return type(encoded) == "string" and encoded:match("^MSUF3:") and encoded or nil
end

function HostBridge.StyleFrameFactory(compact, modes)
    if not modes then return compact end
    return HostBridge.TransformFrameFactory(compact, Suite.InstallerFrameColors.Apply, modes)
end

-- Share the fitted Nexus export between setup screens using the same scale and codec.
local lastNexusSource, lastNexusScale, lastNexusCompact, lastNexusEncode, lastNexusDecode
local function NexusCompact(compact, viewport)
    viewport = viewport or Suite.InstallerPreviewModel.Viewport()
    local scale = Suite.InstallerLayout.NexusScale(viewport)
    if compact == lastNexusSource and scale == lastNexusScale
        and MSUF_EncodeCompactTable == lastNexusEncode and MSUF_TryDecodeCompactString == lastNexusDecode then return lastNexusCompact end
    local result = HostBridge.TransformFrameFactory(compact, Suite.InstallerProfiles.FitFrames, {layout="nexus", scale=scale, view=viewport})
    if not result then return nil end
    lastNexusSource, lastNexusScale, lastNexusCompact = compact, scale, result
    lastNexusEncode, lastNexusDecode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    return result
end

-- The optional layouts come from the setup presets (Core/Presets.lua); the
-- standard Suite and Forever frames stay in the core.
local function FrameSource(layout)
    if not Suite.Presets.IsLayout(layout) then return HostBridge.FactoryFrameCompact(layout == "forever") end
    return layout == "modernDark" and HostBridge.ModernDarkFrameCompact() or Suite.Presets.Layout(layout, "Frames")
end
function HostBridge.LayoutFrameCompact(layout, viewport, source)
    local compact = source or FrameSource(layout)
    if not compact or not Suite.Presets.IsLayout(layout) then return compact end
    if layout == "nexus" then return NexusCompact(compact, viewport) end
    local options = {layout=layout, view=viewport or Suite.InstallerPreviewModel.Viewport()}
    -- Even at 100% the authored frames still carry cross-panel anchors.
    return HostBridge.TransformFrameFactory(compact, Suite.InstallerProfiles.FitFrames, options)
end

function HostBridge.FactoryFramePreview(layout)
    local compact = FrameSource(layout)
    if type(compact) ~= "string" then return nil end
    if framePreviews[compact] then return framePreviews[compact] end
    local envelope = HostBridge.FrameEnvelope(compact)
    local frames = type(envelope) == "table" and envelope.payload
    if type(frames) ~= "table" then return nil end
    framePreviews[compact] = frames
    return frames
end

-- MSUF's own Blizzard adapter can register the same Blizzard surface a suite
-- module now owns (Minimap, Blizzard's damage meter). While a suite owner
-- claims its key, that record reports disabled. Records are looked up at call
-- time by MSUF, so wrapping isEnabled needs no MSUF change; re-created records
-- are wrapped again at the next session start.
local suppressed, wrapped, EMPTY = {}, setmetatable({}, { __mode = "k" }), {}
function HostBridge.RefreshSuppressedEditElements()
    local em = _G.MSUF_EM2
    local external = em and em.ExternalElements
    if type(external) ~= "table" or type(external.GetRecord) ~= "function" then return end
    for key in pairs(suppressed) do
        local record = external.GetRecord(key)
        if type(record) == "table" and not wrapped[record] then
            local original = record.isEnabled
            wrapped[record] = true
            record.isEnabled = function(...)
                if next(suppressed[key] or EMPTY) then return false end
                if type(original) == "function" then return original(...) end
                return true
            end
        end
    end
end

function HostBridge.SuppressEditElement(owner, key, claim)
    suppressed[key] = suppressed[key] or {}
    suppressed[key][owner] = claim and true or nil
    if claim then HostBridge.RefreshSuppressedEditElements() end
end

-- Profile references are read-only outside the host's variant adapter.
function HostBridge.FrameStore() return _G.MSUF_GlobalDB end
local function FrameProfiles()
    local root = HostBridge.FrameStore()
    return type(root) == "table" and type(root.profiles) == "table" and root.profiles or nil
end

function HostBridge.FrameProfile(name)
    local profiles = FrameProfiles()
    return profiles and profiles[name]
end

function HostBridge.HasFrameProfiles() return FrameProfiles() ~= nil end
function HostBridge.FrameProfileNames()
    local names = {}
    for name in pairs(FrameProfiles() or {}) do names[#names + 1] = name end
    return names
end

function HostBridge.CurrentFrameProfile()
    return _G.MSUF_DB
end

-- copy: the frames are this account's own (Profiles_ExportSelectionToString with copy), so they keep their variants.
function HostBridge.ImportFrameProfile(name, frames, copy)
    local native = _G.MSUF_Profiles_ImportIntoNewProfile
    if type(native) == "function" then return native(name, frames, nil, copy) end
    local profiles = FrameProfiles()
    local ok, why = _G.MSUF_Profiles_ImportExternal(frames, name)
    if ok ~= true or type(profiles[name]) ~= "table" then
        if profiles[name] ~= nil then _G.MSUF_DeleteProfile(name) end
        return false, why or "Frame profile import failed"
    end
    if _G.MSUF_SwitchProfile(name) == true and _G.MSUF_ActiveProfile == name then return true end
    if _G.MSUF_ActiveProfile ~= name then _G.MSUF_DeleteProfile(name) end
    return false, "Frame profile could not be activated"
end

function HostBridge.ProfileVariantServices()
    local host = HostNamespace()
    if not host then return end
    return host.ProfileFields, host.ProfileVariants, host.ProfileSync, host.ProfileRuntime
end

function HostBridge.EquipmentVariantNames(profile)
    local _, variants = HostBridge.ProfileVariantServices()
    if not variants or not variants.ApplyEquipmentVariant then return {} end
    local frames = HostBridge.FrameProfile(profile)
    local schema = type(frames) == "table" and frames.profileVariants
    local entries = type(schema) == "table" and schema.entries
    local names = {}
    if type(entries) == "table" then
        for _, entry in ipairs(entries) do
            if type(entry) == "table" and entry.enabled ~= false and type(entry.name) == "string" then
                names[#names + 1] = entry.name
            end
        end
    end
    table.sort(names)
    return names
end

function HostBridge.ApplyEquipmentVariant(name)
    local _, variants = HostBridge.ProfileVariantServices()
    if variants and variants.ApplyEquipmentVariant then return variants.ApplyEquipmentVariant(name) end
    return name == nil
end

function HostBridge.ManualProfileVariant()
    local _, variants = HostBridge.ProfileVariantServices()
    if variants and variants.GetManual then return variants.GetManual() end
end

-- Data-only handoff; rendering and settings belong entirely to MSUF.
function HostBridge.MigrateLegacyCastbarArtwork(root)
    local host = HostNamespace()
    local normalize = host.ProfileNormalize
    if not normalize or not normalize.MigrateSuiteCastbarArtwork then return end
    for name, profile in pairs(root and root.profiles or {}) do
        local modules = type(profile) == "table" and profile.suite and profile.suite.modules
        local legacy = modules and modules.castbarArt
        if type(legacy) == "table" then
            local frames = HostBridge.FrameProfile(name)
            local accepted, changed = normalize.MigrateSuiteCastbarArtwork(frames, legacy)
            if accepted then modules.castbarArt = nil end
            if changed and frames == HostBridge.CurrentFrameProfile() then
                local config = host.Castbars and host.Castbars.Config
                if config then
                    config.Invalidate("texture")
                    config.Compile("style")
                end
            end
        end
    end
end

function HostBridge.GroupFrames() return HostNamespace().GF end

function HostBridge.FirstRunPending()
    local firstLoad = HostNamespace().FirstLoad6
    return type(firstLoad) == "table" and type(firstLoad.IsFirstRunPending) == "function"
        and firstLoad:IsFirstRunPending() == true
end

function HostBridge.HasFreshFrameSetup()
    local firstLoad = HostNamespace().FirstLoad6
    local state = firstLoad and firstLoad:GetState()
    return state and state.installKind == "fresh" and state.status == "pending"
        and HostBridge.ActiveFrameProfileName() == "Default"
end

function HostBridge.FactoryFrameCompact(forever)
    local host = HostNamespace()
    if forever then
        return Suite.Client.isForever and host and host.MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT
            or Suite.ForeverFactoryFramesCompact
    end
    return not Suite.Client.isForever and host and host.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT
        or Suite.ClassicFactoryFramesCompact
end

function HostBridge.ResourceStackNeedsRepair(profile, force)
    local db = _G.MSUF_DB
    if type(db) ~= "table" or type(db.bars) ~= "table" or type(db.player) ~= "table" then return nil end
    local bars, player = db.bars, db.player
    return force or (bars.classPowerAnchorToCooldown ~= true
        and (player.powerBarDetached == true and player.detachedPowerBarAnchorToClassPower == true
            or profile == "forever" and bars.classPowerOffsetY == -41))
end
function HostBridge.CooldownAnchor()
    local db = _G.MSUF_DB
    local general = type(db) == "table" and db.general or nil
    local wants = type(general) == "table" and general.anchorToCooldown == true
    return wants, wants and type(_G.MSUF_GetSuiteCooldownAnchor) == "function"
end
-- Resolve host profile operations at use time, including replaced providers.
local PROFILE_METHODS = {
    ApplyCurrentProfileGlobalUiScale = "MSUF_ApplyCurrentProfileGlobalUiScale",
    DeleteProfile = "MSUF_DeleteProfile",
    GetDefaultProfileForNewCharacters = "MSUF_GetDefaultProfileForNewCharacters",
    GetPixelPerfectScale = "MSUF_GetPixelPerfectScale",
    Profiles_ExportSelectionToString = "MSUF_Profiles_ExportSelectionToString",
    Profiles_ImportExternal = "MSUF_Profiles_ImportExternal",
    Profiles_ImportIntoNewProfile = "MSUF_Profiles_ImportIntoNewProfile",
    SetCurrentProfileScreenReferenceHeight = "MSUF_SetCurrentProfileScreenReferenceHeight",
    SetDefaultProfileForNewCharacters = "MSUF_SetDefaultProfileForNewCharacters",
    SwitchProfile = "MSUF_SwitchProfile",
}
HostBridge.Profiles = setmetatable({}, { __index = function(_, operation)
    local name = PROFILE_METHODS[operation]
    local api = operation == "BeginImport" and HostTable()
    local callback = name and _G[name] or api and api.Profiles_BeginImport
    return type(callback) == "function" and callback or nil
end })
function HostBridge.ActiveFrameProfileName() return _G.MSUF_ActiveProfile end
function HostBridge.ProfileWasUnboundAtLogin() return _G.MSUF_ProfileWasUnboundAtLogin == true end
function HostBridge.BossTargetIndicator() return _G.MSUF_NS.BossTargetIndicator end
function HostBridge.ProfileWorkbench()
    local api = CoreAPI()
    return api and api.GetProfileWorkbench and api.GetProfileWorkbench() or nil
end
-- Optional host diagnostics (v1 tables, nil on hosts without the getter):
-- the taint report and MSUF 7.0's stutter monitor (load loads its options addon).
local function HostDiagnostic(name, ...)
    local api = HostTable()
    local get = api and api[name]
    if type(get) ~= "function" then return nil end
    local diagnostic = get(...)
    if type(diagnostic) == "table" and diagnostic.version == 1 then return diagnostic end
end
function HostBridge.TaintReport() return HostDiagnostic("GetTaintReport") end
function HostBridge.StutterMonitor(load) return HostDiagnostic("GetStutterMonitor", load == true) end
function HostBridge.NameplateSettingsGetter()
    local api = HostTable()
    return api and api.GetNameplateSettings
end
function HostBridge.NPCColors()
    local host = HostNamespace()
    return host and host.Public and host.Public.Colors
end
return HostBridge
