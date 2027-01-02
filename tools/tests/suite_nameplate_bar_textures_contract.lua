local root = ...
local function Hook(owner, key, callback)
    if type(owner) == "string" then owner, key, callback = _G, owner, key end
    local original = owner[key]
    owner[key] = function(self, ...)
        -- Like the real hooksecurefunc, the hooked call keeps the original's results.
        local results = { original(self, ...) }
        callback(self, ...)
        return unpack(results)
    end
end
hooksecurefunc = Hook
NamePlateSetupOptions = { useClassicHealthBar = false }
local reads, observes, checks = 0, 0, 0
local combat, events = false, {}
local sharedColors = { .2, .5, .8, .8, .3, .1 }
local secretLocked = {}
local secretInterruptible = {}
local sawSecretTint = false
function CreateColor(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1 }
end
C_CurveUtil = { EvaluateColorValueFromBoolean = function(value, ifTrue, ifFalse)
    return (value == secretLocked or value == true) and ifTrue or ifFalse
end }
function CreateFrame()
    local frame = {}
    function frame:SetScript(_, fn) self.event = fn end
    function frame:RegisterEvent(name) events[name] = self end
    function frame:UnregisterEvent(name) events[name] = nil end
    return frame
end
local function EndCombat()
    combat = false
    local frame = assert(events.PLAYER_REGEN_ENABLED)
    frame.event(frame)
    assert(not events.PLAYER_REGEN_ENABLED, "a completed retry retained its event")
end
local private = {
    Selection = { RepaintBackground = function() end },
    NS = {
        Public = function(value)
            return value ~= "secret" and value ~= secretLocked and value ~= secretInterruptible
        end,
        Safety = { IsForbidden = function(region)
            checks = checks + 1
            return region.forbidden
        end },
        Client = {},
        AnchorPoints = {},
        HostBridge = { CurrentFrameProfile = function() end, Namespace = function()
            return { Public = { ResolveCastbarColors = function() return unpack(sharedColors) end } }
        end },
        RGB = function(hex)
            return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
        end,
        IsCombatLocked = function() return combat end,
        InCombat = function() return combat end,
        ResolveTexture = function(key)
            reads = reads + 1
            return key
        end,
    },
    Layout = { Observe = function() observes = observes + 1 end },
}
private.Suite = private.NS
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
plateSupport.NameplateKinds(root, private.NS)
local function Views(config) return plateSupport.NameplateViews(private.NS, config) end
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateExtensions.lua"))("Suite", private.NS)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("Nameplates", private)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeBars.lua"))("Suite", private.NS)
local function Region(atlas)
    local region = { atlas = atlas, writes = 0 }
    function region:CanBeAccessedInContext() return not self.locked end
    function region:GetAtlas() return self.atlas end
    function region:GetTexture() return self.path end
    function region:SetTexture(path)
        assert(not self.locked and not self.forbidden)
        self.atlas, self.path, self.writes = nil, path, self.writes + 1
        return true
    end
    function region:SetAtlas(value)
        self.atlas, self.path = value, nil
        self.coords, self.slice = { .25, .75, .1, .9 }, true
    end
    function region:ClearTextureSlice() self.slice = nil end
    function region:SetTexCoord(...) self.coords = { ... } end
    function region:SetDrawLayer(layer) self.layer = layer end
    function region:SetTextureSliceMargins(...) self.slice = { ... } end
    function region:SetVertexColor(...) self.tint = { ... } end
    function region:SetVertexColorFromBoolean(value, ifTrue, ifFalse)
        if value == secretLocked then sawSecretTint = true end
        local color = C_CurveUtil.EvaluateColorValueFromBoolean(value, ifTrue, ifFalse)
        self:SetVertexColor(color.r, color.g, color.b, color.a)
    end
    function region:SetColorTexture(...) self.color = { ... } end
    function region:AddMaskTexture(mask) assert(not self.mask) self.mask = mask end
    function region:RemoveMaskTexture(mask) assert(self.mask == mask) self.mask = nil end
    function region:SetVertexOffset(index, x, y)
        assert(not self.locked and not self.forbidden, "restricted texture geometry write")
        self.vertices = self.vertices or {}
        self.vertices[index] = { x, y }
        self.vertexWrites = (self.vertexWrites or 0) + 1
    end
    return region
end

assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("Suite", private.NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateCastWarning.lua"))("Suite", private.NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("Suite", private.NS)
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("Suite", private.NS)
plateSupport.SquareShape(root, private.NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("Suite", private.NS)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastSettings.lua"))("Nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateTextureRegions.lua"))("Nameplates", private)
assert(loadfile(root .. "/MSUF_Suite_Nameplates/SlantedHealth.lua"))("Nameplates", private)
assert(loadfile((arg and arg[2]) or root .. "/MSUF_Suite_Nameplates/Textures.lua"))("Nameplates", private)
local T = private.Textures
local function ConfigureTextures(config, style, perType)
    local views, styles = Views(config), {}
    local settings = {}
    for _, scope in ipairs(private.NS.NameplateKinds.List) do
        settings[scope] = perType and perType[scope] or views[scope]
        styles[scope] = style
    end
    return T.Configure(settings, styles)
end
local health = { barTexture = Region("native-health"), bgTexture = Region("native-background") }
local function FitsHealth(texture)
    -- Blizzard's Modern background quad has asymmetric outsets. After moving
    -- each vertex the drawn corners must coincide with the health bar.
    local native = { { -2, 3 }, { -2, -6 }, { 6, 3 }, { 6, -6 } }
    for i, point in ipairs(native) do
        local v = texture.vertices and texture.vertices[i]
        if not v or v[1] + point[1] ~= 0 or v[2] + point[2] ~= 0 then return false end
    end
    return true
end
local fill = Region("ui-castingbar-filling-standard")
local cast = { Background = Region("native-cast-background"), barType = "standard", unit = "nameplate1",
    color = { 1, 1, 1, 1 } }
CastingBarTypeInfo = {
    standard = { filling = "ui-castingbar-filling-standard", full = "ui-castingbar-full-standard" },
    channel = { filling = "ui-castingbar-filling-channel", full = "ui-castingbar-full-channel" },
    uninterruptable = { filling = "ui-castingbar-uninterruptable", full = "ui-castingbar-uninterruptable" },
    interrupted = { filling = "ui-castingbar-interrupted", full = "ui-castingbar-interrupted" },
}
cast.Background:SetAtlas("native-cast-background")
function cast:IsShown() return true end
function cast:IsVisible() return self.visible ~= false end
function cast:IsProtected() return self.protected == true end
function UnitCastingInfo() return nil, nil, nil, nil, nil, nil, nil, cast.notInterruptible end
function UnitChannelInfo() return nil, nil, nil, nil, nil, nil, cast.channelLocked end
function cast:GetStatusBarTexture() return fill end
function cast:SetStatusBarColor(...) self.color = { ... } end
function cast:SetStatusBarTexture(asset)
    if self.rejectCustom and asset == "cast" then return false end
    self.statusBarAsset, self.colorFill = asset, nil
    if asset:find("^ui%-castingbar%-") then
        fill:SetAtlas(asset)
    else
        if self.swapFill then
            self.swapFill = false
            fill = Region()
        end
        -- The widget can update its own region even if Lua can't write to it.
        local locked = fill.locked
        fill.locked = false
        local ok = fill:SetTexture(asset)
        fill.locked = locked
        if self.lockNewFill then fill.locked = true end
        fill:SetTexCoord(0, 1, 0, 1)
        fill:SetVertexColor(1, 1, 1, 1)
        if not self.noSetterResult then return ok end
        return
    end
    return true
end
function cast:SetColorFill(...) self.colorFill = { ... } end
function cast:PlayInterruptAnims() end
-- Nameplate castbars carry no playCastFX: Blizzard's PlayFinishAnim returns at once in both clients.
function cast:PlayFinishAnim() end
function cast:RenderProgress()
    -- Model progress and fade draws using the widget's stored color.
    fill:SetVertexColor(unpack(self.color))
end
function cast:HookScript(name, callback)
    local previous = self[name]
    self[name] = previous and function(frame, ...)
        previous(frame, ...)
        callback(frame, ...)
    end or callback
end
function cast:UpdateBarFillTexture(full)
    if self.classicStyleCastBar then
        self:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        self:SetStatusBarColor(0, 1, 0)
    else
        self:SetStatusBarTexture(full and self.fullAtlas or self.nativeAtlas)
        self:SetStatusBarColor(1, 1, 1)
    end
end
cast.statusBarAsset = fill.atlas
local uf = { isFriend = false, HealthBarsContainer = { healthBar = health }, CastBarsContainer = { castBar = cast } }
local config = { nativeHealthFillTexture = "health", nativeHealthBackgroundTexture = "healthBack",
    nativeCastFillTexture = "cast", nativeCastBackgroundTexture = "castBack" }
ConfigureTextures(config)
cast.barType, cast.notInterruptible = "secret", secretLocked
fill.atlas = "secret"
T.Apply(uf)
assert(health.barTexture.path == "health" and health.bgTexture.path == "healthBack")
assert(FitsHealth(health.bgTexture), "the selected Modern background extends past the health bar")
assert(fill.path == "cast" and cast.Background.path == "castBack")
assert(cast.statusBarAsset == "cast", "the status bar still uses Blizzard's atlas to calculate progress coordinates")
assert(sawSecretTint and fill.tint[1] == .8 and fill.tint[2] == .3, "restricted cast color must reach the active fill texture")
cast:RenderProgress()
assert(fill.tint[1] == .8 and fill.tint[2] == .3, "a running restricted cast rendered with the native color")
assert(cast.Background.coords[1] == 0 and cast.Background.coords[2] == 1
    and cast.Background.coords[3] == 0 and cast.Background.coords[4] == 1,
    "the custom castbar background kept atlas coordinates")
local initialChecks, initialReads = checks, reads
assert(initialReads == 4 * #private.NS.NameplateKinds.List, "each type must resolve its four configured textures once")
ConfigureTextures(config)
for _ = 1, 100 do T.Apply(uf) end
assert(checks == initialChecks and reads == initialReads and observes == 1, "unchanged plates still run texture work")
assert(health.barTexture.writes == 1 and fill.writes == 1 and cast.Background.writes == 1
    and health.bgTexture.vertexWrites == 4)
cast.nativeAtlas = "ui-castingbar-filling-channel"
cast.barType, cast.notInterruptible, cast.channelLocked = "secret", nil, secretLocked
cast:UpdateBarFillTexture(false)
assert(fill.tint[1] == .8 and fill.tint[2] == .3, "a channel already running when the plate appears lost its lock color")
cast.channelLocked = false
cast:UpdateBarFillTexture(false)
local startWrites = fill.writes
cast:OnEvent("UNIT_SPELLCAST_CHANNEL_START")
assert(fill.writes == startWrites, "the start event painted the fill its UpdateBarFillTexture had just painted")
cast:SetStatusBarTexture(cast.nativeAtlas)
cast.noSetterResult = true
cast.swapFill = true
local originalFill = fill
cast:OnEvent("UNIT_SPELLCAST_CHANNEL_START")
cast.noSetterResult = false
assert(fill ~= originalFill, "test did not recreate the replacement widget")
assert(cast.statusBarAsset == "cast", "the final native start event left Blizzard's texture visible")
assert(fill.tint[1] == .2 and fill.tint[3] == .8, "the replacement must be tinted even when the setter returns no value")
combat, cast.lockNewFill, cast.swapFill = true, true, true
cast:OnEvent("UNIT_SPELLCAST_CHANNEL_START")
assert(fill.locked and cast.color[1] == .2 and cast.color[3] == .8 and events.PLAYER_REGEN_ENABLED,
    "a replacement whose texture cannot be accessed left the native bar white")
cast.lockNewFill, fill.locked, fill.slice = false, false, { 1, 1, 1, 1 }
do
    local replay, inCombat = nil, private.NS.InCombat
    private.NS.InCombat = function() return true end
    private.NS.CombatGate = { RunOrDefer = function(key, callback)
        assert(key == "nameplates:textures")
        replay = callback
    end }
    combat = false
    local frame = assert(events.PLAYER_REGEN_ENABLED)
    frame.event(frame)
    assert(replay and fill.slice, "the native fill changed while the player was still fighting")
    private.NS.InCombat, private.NS.CombatGate = inCombat, nil
    replay()
    assert(not events.PLAYER_REGEN_ENABLED, "the completed texture replay retained its event")
end
assert(fill.tint[1] == .2 and fill.tint[3] == .8 and not fill.slice,
    "retry did not finish preparing the replacement region")
local textureWrites = fill.writes
sharedColors[1] = .4
T.RefreshCastColors()
assert(fill.tint[1] == .4 and fill.writes == textureWrites, "a host color change should only recolor the active cast")
config.nativeCastFillColor = "00ff00"
ConfigureTextures(config)
T.Apply(uf)
assert(fill.tint[1] == 0 and fill.tint[2] == 1, "the Nameplates override did not supersede the shared color")
config.nativeCastFillColor = ""
ConfigureTextures(config)
T.Apply(uf)
assert(fill.tint[1] == .4, "clearing the override did not restore the shared color")
cast.nativeAtlas = "ui-castingbar-uninterruptable"
cast.barType = "uninterruptable"
cast:UpdateBarFillTexture(false)
assert(fill.path == "cast" and fill.tint[1] == .8 and fill.tint[2] == .3)
config.nativeCastLockedColor = "ff00ff"
ConfigureTextures(config)
T.Apply(uf)
assert(fill.tint[1] == 1 and fill.tint[2] == 0 and fill.tint[3] == 1, "the locked color override was ignored")
config.nativeCastLockedColor = ""
ConfigureTextures(config)
T.Apply(uf)
cast.barType, cast.notInterruptible = "secret", secretLocked
cast:UpdateBarFillTexture(false)
cast.notInterruptible, cast.channelLocked = nil, false
cast.fullAtlas = CastingBarTypeInfo.standard.full
cast:UpdateBarFillTexture(true)
assert(fill.tint[1] == .8 and fill.tint[2] == .3, "completion read interruptibility after the cast ended")
local finishWrites = fill.writes
cast:PlayFinishAnim()
assert(fill.writes == finishWrites and fill.tint[1] == .8 and fill.tint[2] == .3,
    "the finish painted the fill its completion had just painted")
cast:SetStatusBarTexture(cast.fullAtlas)
cast:PlayFinishAnim()
assert(cast.statusBarAsset == "cast" and fill.tint[1] == .8 and fill.tint[2] == .3,
    "a fill write between the completion and the finish was not repainted")
cast:RenderProgress()
assert(fill.tint[1] == .8 and fill.tint[2] == .3, "the native fade still has a white status bar color")
cast.barType, cast.notInterruptible = "secret", secretInterruptible
cast:UpdateBarFillTexture(false)
cast.notInterruptible = nil
cast:UpdateBarFillTexture(true)
cast:PlayFinishAnim()
cast:RenderProgress()
assert(fill.tint[1] == .4 and fill.tint[3] == .8, "the finished restricted interruptible cast lost its active color")
cast.barType = "standard"
cast:UpdateBarFillTexture(false)
cast:RenderProgress()
assert(fill.tint[1] == .4 and fill.tint[3] == .8, "a running Fireball lost its inherited color")
cast:UpdateBarFillTexture(true)
cast:PlayFinishAnim()
cast:RenderProgress()
assert(fill.tint[1] == .4 and fill.tint[3] == .8, "the next completed cast inherited the previous lock")
config.nativeCastFillColor = "00ff00"
ConfigureTextures(config)
T.Apply(uf)
cast:RenderProgress()
assert(fill.tint[1] == 0 and fill.tint[2] == 1, "a color change during fade left the previous native color")
config.nativeCastFillColor = ""
ConfigureTextures(config)
T.Apply(uf)
config.nativeCastFillTexture = ""
ConfigureTextures(config)
T.Apply(uf)
assert(cast.statusBarAsset == cast.fullAtlas and cast.color[1] == 1 and cast.color[2] == 1,
    "disabling the custom texture during fade retained its native color")
config.nativeCastFillTexture = "cast"
ConfigureTextures(config)
T.Apply(uf)
for _, kind in ipairs({ "standard", "channel", "uninterruptable", "interrupted" }) do
    cast.barType = kind
    cast.fullAtlas = CastingBarTypeInfo[kind].full
    cast:UpdateBarFillTexture(true)
    assert(cast.statusBarAsset == "cast" and fill.path == "cast" and not fill.slice,
        "a terminal cast state replaced the selected texture: " .. kind)
    if kind == "interrupted" then assert(fill.tint[1] > fill.tint[2]) end
end
cast.barType = "secret"
cast:PlayInterruptAnims()
cast:RenderProgress()
assert(fill.tint[1] == 1 and fill.tint[2] == .25, "the status bar lost its red interrupt feedback")
cast.barType = "uninterruptable"
function fill:GetAtlas() error("Cast texture readback is unavailable") end
function fill:GetTexture() error("Cast texture readback is unavailable") end
cast:UpdateBarFillTexture(false)
assert(fill.path == "cast")
health.bgTexture.vertices = nil -- Blizzard has just rebuilt the native art.
T.OnAnchors(uf)
assert(FitsHealth(health.bgTexture), "a native refresh lost the custom background fit")
assert(health.barTexture.writes == 2 and cast.Background.writes == 2 and observes == 1)
NamePlateSetupOptions.useClassicHealthBar = true
T.OnAnchors(uf)
assert(health.bgTexture.vertices[4][1] == 0 and health.bgTexture.vertices[4][2] == 0,
    "changing style retained Modern offsets")
NamePlateSetupOptions.useClassicHealthBar = false
T.OnAnchors(uf)
assert(FitsHealth(health.bgTexture), "returning to Modern lost the custom background fit")
config.enemyOutlineMode = 2
ConfigureTextures(config)
T.Apply(uf)
assert(health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG" and health.barTexture.path == "health",
    "the Blizzard outline must restore its background and keep the custom fill")
uf.isFriend = true
T.Apply(uf)
assert(FitsHealth(health.bgTexture), "a faction change did not restore the custom background for the new side")
uf.isFriend = false
T.Apply(uf)
assert(health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG")
config.enemyOutlineMode = 3
ConfigureTextures(config)
T.Apply(uf)
assert(FitsHealth(health.bgTexture), "Custom outline did not restore the selected background")
T.Restore(uf)
assert(fill.atlas == cast.nativeAtlas and cast.statusBarAsset == cast.nativeAtlas
    and cast.Background.atlas == "ui-castingbar-background")
assert(health.barTexture.atlas == "UI-HUD-CoolDownManager-Bar")
assert(health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG")
for i = 1, 4 do
    assert(health.bgTexture.vertices[i][1] == 0 and health.bgTexture.vertices[i][2] == 0,
        "reset retained an offset on Blizzard's artwork")
end
cast:UpdateBarFillTexture(false)
assert(fill.atlas == cast.nativeAtlas, "a released plate still overrides its castbar")
T.OnAnchors(uf)
assert(health.barTexture.atlas == "UI-HUD-CoolDownManager-Bar", "a pooled plate was repainted")

NamePlateSetupOptions.useClassicHealthBar = true
cast.classicStyleCastBar = true
health.bgTexture.locked = true
T.Apply(uf)
assert(health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG")
health.bgTexture.locked = false
T.Apply(uf)
assert(health.bgTexture.path == "healthBack" and health.bgTexture.coords[3] == 0)
assert(not FitsHealth(health.bgTexture), "Classic border art received Modern offsets")
ConfigureTextures({})
T.Restore(uf)
assert(health.bgTexture.path == "Interface\\Tooltips\\Nameplate-Border" and health.bgTexture.coords[3] == .5)
assert(cast.Background.color[4] == .5 and cast.Background.tint[4] == 1)

NamePlateSetupOptions.useClassicHealthBar = false
cast.classicStyleCastBar = false
ConfigureTextures(config)
T.Apply(uf)
combat, fill.locked = true, true
local healthWritesBeforeCast = health.barTexture.writes
cast:UpdateBarFillTexture(false)
assert(fill.path == "cast" and cast.color[1] == .8 and cast.color[2] == .3 and events.PLAYER_REGEN_ENABLED,
    "the inaccessible old cast texture prevented replacing the asset and applying color")
fill.locked = false
EndCombat()
assert(fill.path == "cast")
assert(health.barTexture.writes == healthWritesBeforeCast, "a cast-only retry rewrote the health fill")

cast.rejectCustom = true
cast.barType, cast.notInterruptible = "secret", secretInterruptible
cast.nativeAtlas = CastingBarTypeInfo.standard.filling
cast:UpdateBarFillTexture(false)
assert(fill.atlas == cast.nativeAtlas and cast.color[1] == .4 and cast.color[3] == .8,
    "the active cast was left white when the status bar declined the replacement asset")
config.nativeCastFillTexture = ""
ConfigureTextures(config)
T.Apply(uf)
assert(fill.atlas == cast.nativeAtlas and cast.color[1] == 1 and cast.color[2] == 1 and cast.color[3] == 1,
    "disabling the custom cast texture retained a color-only override")
config.nativeCastFillTexture, cast.rejectCustom = "cast", false
cast.barType, cast.notInterruptible = "standard", nil
ConfigureTextures(config)
T.Apply(uf)

combat, fill.locked, health.bgTexture.locked = true, true, true
ConfigureTextures({})
T.RestoreAll()
assert(fill.path == "cast" and health.bgTexture.path == "healthBack")
fill.locked, health.bgTexture.locked = false, false
EndCombat()
assert(fill.atlas == cast.nativeAtlas and health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG")

combat = true
uf.CanBeAccessedInContext = function() return not combat end
ConfigureTextures(config)
T.Apply(uf)
assert(events.PLAYER_REGEN_ENABLED and fill.atlas == cast.nativeAtlas)
ConfigureTextures({})
T.RestoreAll()
assert(not events.PLAYER_REGEN_ENABLED, "turning textures off retained a deferred paint")
combat = false
uf.forbidden = true
ConfigureTextures(config)
T.Apply(uf)
assert(health.bgTexture.atlas == "UI-HUD-CoolDownManager-Bar-BG" and observes == 3,
    "a forbidden plate reached the layout hook")

uf.forbidden = false
T.Apply(uf)
cast:SetColorFill(0, 0, 0, 0)
cast.barType = "secret"
config.nativeCastFillTexture = "differentCast"
ConfigureTextures(config)
T.Apply(uf)
assert(cast.colorFill and cast.colorFill[4] == 0, "a texture change replaced the empowered stage backing")
cast:UpdateBarFillTexture(true)
assert(cast.statusBarAsset == cast.fullAtlas, "an empowered finish was painted over its stage art")
cast.barType = "uninterruptable"
cast:UpdateBarFillTexture(false)
assert(cast.statusBarAsset == "differentCast", "the next normal cast did not pick up the new texture")
config.look = 1
ConfigureTextures(config)
T.Apply(uf)
assert(cast.Background.tint[1] > 0, "Jundies tinted a custom background pure black")
config.nativeCastBackgroundTexture = "Solid"
ConfigureTextures(config)
T.Apply(uf)
assert(cast.Background.tint[1] == 0 and cast.Background.tint[4] == .5, "Jundies lost its default dark background")
T.Restore(uf)
config.look, config.nativeCastFillTexture, config.nativeCastBackgroundTexture = nil, "cast", "castBack"
ConfigureTextures(config)
do
    local previewOptions = { Suite = setmetatable({
        ResolveTexture = function(key) return key ~= "" and key or nil end,
    }, { __index = private.NS }) }
    local path = (arg and arg[3]) or root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewDecor.lua"
    -- The plate's states (uninterruptible, interrupted) and the cast outline painter.
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewState.lua"))("Options", previewOptions)
    assert(loadfile(path))("Options", previewOptions)
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewExtras.lua"))("Options", previewOptions)
    local values = { look = 1, enemy = true, nativeCastFillTexture = "cast" }
    local function Get(_, key) return values[key] end
    previewOptions.NameplatesRegistry = { Stored = function(scope, key)
        return private.NS.NameplateKinds.BitsOf[key] and private.NS.NameplateKinds.Key(scope, key) or key
    end }
    previewOptions.S = { Config = function() return plateSupport.NameplateConfig(private.NS, values) end }
    previewOptions.catalog = { nameplates = { rules = {} } }
    local sample = {
        prefix = "enemy",
        cast = { GetFrameLevel = function() return 1 end },
        castProgress = cast,
        castBack = Region(),
    }
    local editor, metrics = {}, { scope = "enemy", opacity = true }
    local Paint = previewOptions.NameplatesPreviewDecor.CastPresentation
    Paint(editor, sample, metrics, Get)
    assert(sample.castBack.atlas == "ui-castingbar-background")
    assert(fill.tint[1] == .4 and fill.tint[3] == .8, "preview did not inherit the same cast color")
    values.nativeCastFillColor = "00ff00"
    Paint(editor, sample, metrics, Get)
    assert(fill.tint[1] == 0 and fill.tint[2] == 1, "preview color did not update without changing the texture")
    editor.uninterruptible = true
    Paint(editor, sample, metrics, Get)
    assert(fill.tint[1] == .8 and fill.tint[2] == .3, "preview did not inherit the locked cast color")
    values.nativeCastBackgroundTexture = "castBack"
    Paint(editor, sample, metrics, Get)
    assert(sample.castBack.path == "castBack" and sample.castBack.tint[1] > 0
        and not sample.castBack.slice and sample.castBack.coords[3] == 0 and sample.castBack.coords[4] == 1,
        "the preview masks the selected background with the native atlas or Jundies tint")
    values.nativeCastBackgroundTexture = "Solid"
    Paint(editor, sample, metrics, Get)
    assert(sample.castBack.tint[1] == 0 and sample.castBack.tint[4] == .5)
end
do
    local NS, bridge = private.NS, private.NS.HostBridge
    local originalNamespace, originalProfile = bridge.Namespace, bridge.CurrentFrameProfile
    local coreProfile = { general = { castbarOutlineThickness = 3, castbarBorderR = .2,
        castbarBorderG = .5, castbarBorderB = .7, castbarBorderA = 0, castbarShowSpark = true,
        castbarSparkOverflow = false, castbarFillDirection = "RTL", castbarSpellNameShortening = 1,
        castbarSpellNameMaxLen = 17, castbarShowPushback = true },
        bars = { barOutlineTexture = "BORDER:Stone", barOutlineThickness = 6 } }
    local export = {
        MSUF_GetCastbarTexture = function() return "hostFill" end,
        MSUF_GetCastbarBackgroundTexture = function() return "hostBack" end,
        MSUF_GetCastbarBackgroundColor = function() return .12, .24, .36, .5 end,
        MSUF_GetCastbarTextColor = function() return .3, .5, 1 end,
        MSUF_ResolveInterruptFeedbackCastColor = function() return .9, .4, .2 end,
        MSUF_UpdateCastbarVisuals = function() end,
    }
    local host = originalNamespace()
    host.PublicGlobals = export
    host.Castbars = { Config = { Refresh = function() end } }
    host.BorderStyles = {
        ResolveFrame = function() error("Nameplate cast outline read the Unitframe outline style") end,
    }
    bridge.Namespace = function() return host end
    bridge.CurrentFrameProfile = function() return coreProfile end
    NS.Finite = function(value) return type(value) == "number" and value == value and math.abs(value) < math.huge end
    local changed = 0
    MSUF_UpdateCastbarTextures_Immediate = function() end
    MSUF_ApplyBarOutlineThickness_All = function() end
    bridge.ObserveSharedCastbarStyle(function() changed = changed + 1 end)
    export.MSUF_UpdateCastbarVisuals()
    host.Castbars.Config.Refresh()
    MSUF_UpdateCastbarTextures_Immediate()
    assert(changed == 3, "Castbar menu and color refreshes did not reach Suite")
    MSUF_ApplyBarOutlineThickness_All()
    assert(changed == 3, "the Unitframe outline setting refreshed the Nameplate cast outline")
    MSUF_UpdateCastbarTextures_Immediate, MSUF_ApplyBarOutlineThickness_All = nil, nil

    local style = assert(NS.NameplateStyle.SharedCastbar(3), "the nameplate did not load its inherited Castbar style")
    assert(NS.NameplateStyle.SharedCastbar(2) == nil, "the Blizzard look inherited the MSUF look")
    assert(style.outlineSize == 3 and style.outlineA == 0 and style.outlineB == .7)
    local suiteMode = { look = 3, castTargetHighlightStyle = 1, enemyCastDisplay = 1 }
    local suiteStyle = assert(T.SharedCastbar(suiteMode))
    assert(suiteStyle.targetHighlight and suiteStyle.outlineSize == 3)
    assert(T.SharedCastbar(suiteMode, suiteStyle) == suiteStyle, "unchanged cast target style invalidated the castbar")
    do
        local custom = { look = 3, castBorderSize = 2, castBorderColor = "ff00ff", castTargetHighlightStyle = 1 }
        assert(T.SharedCastbar(custom, suiteStyle) == suiteStyle, "retired cast border keys changed the inherited outline")
        custom.castOutlineSize, custom.castOutlineColor = 6, "3366ff"
        local plate = T.SharedCastbar(custom)
        assert(plate.outlineSize == 4 and plate.outlineG == .4 and plate.outlineB == 1 and plate.outlineA == 1,
            "custom castbar outline ignored the plate's width or color")
        assert(T.SharedCastbar(custom, plate) == plate, "unchanged local outline invalidated the castbar")
        assert(T.SharedCastbar(suiteMode).outlineSize == 3 and coreProfile.general.castbarOutlineThickness == 3,
            "local outline changed the shared castbar or another plate")
        custom.castOutlineSize, custom.castOutlineColor = 2, ""
        plate = T.SharedCastbar(custom, plate)
        assert(plate.outlineSize == 0 and NS.NameplateCastWarning.Width(plate, 1) == 0, "Off retained the red warning rim")
        custom.castOutlineSize = 1
        assert(T.SharedCastbar(custom, suiteStyle) == suiteStyle, "Global did not restore inherited outline settings")
        custom.look = 2
        assert(not T.SharedCastbar(custom), "a local outline took over the Blizzard look")
    end
    suiteMode.castTargetHighlightStyle = 2
    assert(not T.SharedCastbar(suiteMode, suiteStyle).targetHighlight, "Blizzard mode applied the Suite warning")
    suiteMode.castTargetHighlightStyle, suiteMode.enemyCastDisplay, suiteMode.enemyCastTargetHighlight = 1, 2, false
    assert(not T.SharedCastbar(suiteMode).targetHighlight, "a disabled warning installed the Suite style")
    suiteMode.look, suiteMode.enemyCastTargetHighlight = 2, true
    assert(T.SharedCastbar(suiteMode) == nil, "the Blizzard look applied the Suite warning")
    assert(style.reverseFill and style.showSpark and not style.sparkOverflow)
    assert(style.nameMax == 17 and style.shortenName and style.showPushback and style.textB == 1)
    do
        local general, mapko = coreProfile.general, { look = 4 }
        local enabled = T.SharedCastbar(mapko)
        assert(enabled.shortenName == true)
        for _, mode in ipairs({ true, 2, 3, "2", "1" }) do
            general.castbarSpellNameShortening = mode
            assert(T.SharedCastbar(mapko, enabled) == enabled, "lost spell shortening for " .. tostring(mode))
            assert(general.castbarSpellNameShortening == mode, "reading the style rewrote the saved mode")
        end
        general.castbarSpellNameShortening = nil
        local disabled = T.SharedCastbar(mapko, enabled)
        assert(disabled.shortenName == false)
        for _, mode in ipairs({ false, 0, "0", -1, "invalid" }) do
            general.castbarSpellNameShortening = mode
            assert(T.SharedCastbar(mapko, disabled) == disabled, "unexpected spell shortening for " .. tostring(mode))
        end
        general.castbarSpellNameShortening = 1
        assert(T.SharedCastbar(mapko, disabled).shortenName == true)
    end
    local owner, visual = {}, { edges = {} }
    for index = 1, 4 do
        local edge = Region()
        function edge:ClearAllPoints() end
        function edge:SetPoint() end
        function edge:SetHeight() end
        function edge:SetWidth() end
        function edge:Show() self.shown = true end
        function edge:Hide() self.shown = false end
        visual.edges[index] = edge
    end
    local PaintOutline = NS.NameplateStyle.PaintCastOutline
    PaintOutline(visual, owner, style.outlineSize, style)
    assert(visual.edges[1].shown and visual.edges[1].tint[3] == .7 and visual.edges[1].tint[4] == 0)
    coreProfile.general.castbarOutlineThickness, coreProfile.general.castbarBorderA = 2, .65
    local updated = bridge.SharedCastbarStyle()
    PaintOutline(visual, owner, updated.outlineSize, updated)
    assert(visual.borderSize == 2 and visual.edges[1].tint[4] == .65, "Castbar outline updates were ignored")
    coreProfile.general.castbarOutlineThickness = 0
    updated = bridge.SharedCastbarStyle()
    PaintOutline(visual, owner, updated.outlineSize, updated)
    assert(not visual.edges[1].shown, "zero thickness left the normal outline visible")
    local applied, restored
    private.CastAppearance = {
        Apply = function(frame, settings) assert(frame == cast) applied = settings return true end,
        Restore = function(frame) assert(frame == cast) restored = true return true end,
    }
    cast.barType = "standard"
    ConfigureTextures({}, style)
    T.Apply(uf)
    assert(applied == style and fill.path == "hostFill" and cast.Background.path == "hostBack")
    assert(cast.Background.tint[2] == .24 and cast.Background.tint[4] == .5)
    do
        -- The cold-layout handoff: the styled castbar of a painted plate is
        -- told once per layout pass, and nothing else of the plate is painted.
        local appearance = private.CastAppearance
        local plainApply, layouts, applies, owed = appearance.Apply, 0, 0, false
        -- The plate itself stays accessible in this block's combat: the stub
        -- above denies it there, which is tested on its own at the end.
        local blockedAccess = uf.CanBeAccessedInContext
        uf.CanBeAccessedInContext = function() return true end
        appearance.OnLayout = function(frame)
            assert(frame == cast)
            layouts = layouts + 1
        end
        appearance.Apply = function(frame, settings)
            applies = applies + 1
            if owed then T.DeferCast(frame) end
            return plainApply(frame, settings)
        end
        local fillWrites, backWrites = fill.writes, cast.Background.writes
        T.OnLayout(uf)
        assert(layouts == 1 and applies == 0, "the layout handoff missed the styled castbar or repainted the plate")
        assert(fill.writes == fillWrites and cast.Background.writes == backWrites, "the layout handoff wrote textures")
        T.OnLayout({ CastBarsContainer = { castBar = cast } })
        assert(layouts == 1, "an unpainted plate received the layout handoff")
        -- Outside combat an owed cast paint keeps nothing: no event, no repaint.
        T.DeferCast(cast)
        assert(not events.PLAYER_REGEN_ENABLED, "an owed cast paint outside combat registered an event")
        T.Apply(uf)
        assert(applies == 0, "an owed cast paint outside combat repainted a stable plate")
        -- A cast height withheld at a combat layout edge: the Apply is
        -- complete, and its deferral survives it until combat ends.
        combat, owed = true, true
        T.OnAnchors(uf)
        assert(applies == 1 and events.PLAYER_REGEN_ENABLED, "a height withheld in combat lost its combat-end retry")
        T.Apply(uf)
        assert(applies == 2, "a plate that owes a cast height was treated as settled in combat")
        owed = false
        EndCombat()
        assert(applies == 3, "the end of combat did not apply the owing castbar again")
        T.Apply(uf)
        assert(applies == 3, "a settled castbar kept repainting after combat")
        -- A cast event its castbar denied in combat uses the same owner.
        combat = true
        T.DeferCast(cast)
        assert(events.PLAYER_REGEN_ENABLED and applies == 3)
        EndCombat()
        assert(applies == 4, "a denied cast event was not repaired at the end of combat")
        combat = true
        T.DeferCast({})
        assert(not events.PLAYER_REGEN_ENABLED, "an unstyled castbar registered a retry")
        -- A plate the client denies in combat paints nothing and is retried.
        uf.CanBeAccessedInContext = blockedAccess
        T.OnAnchors(uf)
        assert(applies == 4 and events.PLAYER_REGEN_ENABLED, "a denied plate was painted or lost its retry")
        EndCombat()
        assert(applies == 5, "a denied plate was not painted at the end of combat")
        T.Apply(uf)
        assert(applies == 5, "a repaired plate kept repainting after combat")
        combat = false
        appearance.Apply, appearance.OnLayout = plainApply, nil
    end
    cast:PlayInterruptAnims()
    assert(fill.tint[1] == .9 and fill.tint[2] == .4, "interrupted casts ignored the Core feedback color")
    cast:UpdateBarFillTexture(false)

    ConfigureTextures({ nativeCastFillTexture = "localFill", nativeCastBackgroundTexture = "localBack" }, style)
    T.Apply(uf)
    assert(fill.path == "localFill" and cast.Background.path == "localBack", "explicit Nameplates texture selections were overwritten")
    export.MSUF_GetCastbarBackgroundTexture = nil
    ConfigureTextures({}, bridge.SharedCastbarStyle())
    T.Apply(uf)
    assert(cast.Background.color[1] == .12 and cast.Background.color[4] == .5 and cast.Background.tint[1] == 1,
        "shared appearance with unavailable background media retained a decorative Blizzard backdrop")
    ConfigureTextures({})
    T.RestoreAll()
    assert(restored and fill.atlas == cast.nativeAtlas and cast.Background.atlas == "ui-castingbar-background",
        "removing shared cast style retained inherited artwork")
    private.CastAppearance = nil
    bridge.Namespace, bridge.CurrentFrameProfile = originalNamespace, originalProfile
end
do
    local options = { HM = { GetControlTitle = function(widget) return widget.title end } }
    local path = (arg and arg[4]) or root .. "/MSUF_Suite_Options/Menu/Colors.lua"
    assert(loadfile(path))("Options", options)
    local function Row(lines)
        local label, widget = {}, {}
        function label:SetWidth(w) self.width = w end
        function label:SetJustifyH() end
        function label:ClearAllPoints() end
        function label:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
        function label:GetStringHeight() return self.width >= 200 and lines * 14 or lines * 28 end
        function widget:GetWidth() return 44 end
        function widget:ClearAllPoints() end
        function widget:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
        widget.title = label
        return widget
    end
    local controls = { a = Row(4), b = Row(1), c = Row(2) }
    local bottom = options.LayoutColorRows({}, controls, { { id = "a" }, { id = "b" }, { id = "c" } }, -18, 600, 2)
    assert(controls.a.title.width == 235 and controls.a.x == 307 and controls.b.x == 616,
        "color labels and swatches must use the available column width")
    assert(controls.c.title.y == -80 and bottom == -120, "wrapped color labels need room before the next row")
end
local secondHealth = { barTexture = Region("native-health"), bgTexture = Region("native-background") }
local second = { isFriend = false, HealthBarsContainer = { healthBar = secondHealth } }
local thirdHealth = { barTexture = Region("native-health"), bgTexture = Region("native-background") }
local third = { isFriend = false, HealthBarsContainer = { healthBar = thirdHealth } }
local visibleFocus, focusLookups = nil, 0
C_NamePlate = { GetNamePlateForUnit = function(unit)
    assert(unit == "focus")
    focusLookups = focusLookups + 1
    return visibleFocus
end }
function UnitExists(unit) return unit == "focus" end
local visuals = {}
T.Bind(visuals)
local function Paint(plate)
    local hp = plate.HealthBarsContainer.healthBar
    if not visuals[hp] then visuals[hp] = { fill = Region() } end
end
ConfigureTextures({ nativeFocusHealthFillTexture = "focus" })
T.PrepareFocus()
T.PaintAdded(uf, Paint)
assert(health.barTexture.atlas == "UI-HUD-CoolDownManager-Bar" and focusLookups == 2)
visibleFocus = { UnitFrame = second }
T.PaintAdded(second, Paint)
assert(secondHealth.barTexture.path == "focus" and visuals[secondHealth].focusFill == "focus")
T.OnAnchors(second)
assert(secondHealth.barTexture.path == "focus")
local unchangedWrites = thirdHealth.barTexture.writes
local module = { focusUF = second, units = {} }
T.RefreshFocus(module, uf, function() end, function(plate) T.Paint(plate, Paint) end)
assert(secondHealth.barTexture.atlas == "UI-HUD-CoolDownManager-Bar")
assert(health.barTexture.path == "focus" and visuals[secondHealth].focusFill == nil)
assert(thirdHealth.barTexture.writes == unchangedWrites)
T.Restore(uf)
T.OnAnchors(uf)
assert(health.barTexture.atlas == "UI-HUD-CoolDownManager-Bar" and visuals[health].focusFill == nil)
ConfigureTextures({ nativeHealthFillTexture = "normal", nativeFocusHealthFillTexture = "focus" })
T.SetFocus(second)
T.Paint(second, Paint)
T.Paint(uf, Paint)
assert(secondHealth.barTexture.path == "focus" and health.barTexture.path == "normal")
T.SetFocus(uf)
T.Apply(second)
T.Apply(uf)
assert(secondHealth.barTexture.path == "normal" and health.barTexture.path == "focus")
ConfigureTextures({ nativeHealthFillTexture = "normal" })
T.PrepareFocus()
T.Apply(uf)
assert(health.barTexture.path == "normal" and visuals[health].focusFill == nil)

local callbacks, resets = { resolvers = {}, presets = {}, scopes = {} }, {}
local scopedKinds = private.NS.NameplateKinds
local store, confirmed, known = {}, {}, {}
-- hook: the host has RegisterSlantedPresetTarget; scopeTaken: its Bars scope registration is accepted.
local state = { hook = true, scopeTaken = true, sharedSlanted = false, sharedRounded = false }
local P = {
    W = {},
    Gates = {},
    Tr = function(text) return text end,
    Combat = function() return combat end,
    NameplatesWorkspace = { Kind = function() return "enemy" end },
    NameplatesRegistry = {
        Setting = function(key) return known[key] and {} or nil end,
        LegacySection = function(id) return known[id] and id or nil end,
    },
    Suite = { NameplateKinds = scopedKinds, NameplateStyle = private.NS.NameplateStyle,
        NameplateExtensions = private.NS.NameplateExtensions, Client = { isMainline = true }, HostBridge = {
        HasSlantedPresetTarget = function() return state.hook end,
        RegisterSlantedPresetTarget = function(_, key, target) callbacks.presets[key] = target return true end,
        HasSharedSlantedBars = function() return state.sharedSlanted end,
        HasSharedRoundedBars = function() return state.sharedRounded end,
        RegisterBarsScope = function(_, key, _, provider) callbacks.scopes[key] = provider return state.scopeTaken end,
        SelectBarsExtension = function(_, key) callbacks.extension = key end,
        RegisterSearchTargetResolver = function(_, name, resolver) callbacks.resolvers[name] = resolver return true end,
    } },
    catalog = { nameplates = { rules = {} } },
    S = { ResetKeys = function(_, values) resets = values return true end },
    Meta = function(page, _, key, kind, section)
        return { pageKey = page, key = key, kind = kind, sectionId = section, controlId = page .. "/" .. section .. "/" .. key }
    end,
    Get = function(_, key) return store[key] end,
    Set = function(_, key, value) store[key] = value return true end,
    SetMany = function(_, values)
        for key, value in pairs(values) do store[key] = value end
        return true
    end,
    Confirm = function(key, text, accept) confirmed[#confirmed + 1] = { key = key, text = text } accept() end,
    WithHistory = function(label, source, fn) callbacks.history = { label = label, source = source } return fn() end,
    Refresh = function() callbacks.refreshed = (callbacks.refreshed or 0) + 1 end,
    OpenNameplateSetting = function(key) callbacks.opened = key return true end,
    Button = function(_, _, _, _, _, _, click) click() end,
    M = { SelectPage = function(page) callbacks.selected = page end, TrackRefresh = function() end },
}
local function EnemyKey(key)
    return scopedKinds.BitsOf[key] and scopedKinds.Key("enemy", key) or key
end
scopedKinds.Each(function(legacy, _, key) P.catalog.nameplates.rules[key] = { key = key, default = "" } end)
for key in pairs(config) do P.catalog.nameplates.rules[key] = { key = key, default = "" } end
P.catalog.nameplates.rules.nativeFocusHealthFillTexture = { key = "nativeFocusHealthFillTexture", default = "" }
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/DropdownPreview.lua"))("Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplateBarTextures.lua"))("Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplateBarsHostScope.lua"))("Options", P)
local Bars = P.NameplateBarTextures
for _, spec in pairs(Bars.Specs) do
    assert(not spec.keys, "unused section expanded on attach: " .. spec.section)
    local keys = Bars.SectionKeys(spec)
    assert(Bars.SectionKeys(spec) == keys, "repeated lookup rebuilt " .. spec.section)
    local n = 0
    for _, legacy in ipairs(spec.legacy) do
        local mask = scopedKinds.BitsOf[legacy]
        if mask then
            for _, scope in ipairs(scopedKinds.List) do
                local bit = scopedKinds.Bit[scope]
                if mask % (2 * bit) >= bit then
                    n = n + 1
                    assert(keys[n] == scopedKinds.Key(scope, legacy), legacy .. " lost " .. scope)
                end
            end
        else
            n = n + 1
            assert(keys[n] == legacy, "global key changed: " .. legacy)
        end
    end
    assert(#keys == n, "unexpected keys in " .. spec.section)
end
local function Same(a, b)
    for key, value in pairs(a) do if b[key] ~= value then return false end end
    for key, value in pairs(b) do if a[key] ~= value then return false end end
    return true
end
-- The keys a call changes, with their new values.
local function Written(call)
    local before = {}
    for key, value in pairs(store) do before[key] = value end
    call()
    local changed = {}
    for key, value in pairs(store) do if before[key] ~= value then changed[key] = value end end
    return changed
end
local barKeys = { EnemyKey("nativeHealthBackgroundTexture"), EnemyKey("nativeFocusHealthFillTexture"),
    EnemyKey("nativeCastBackgroundTexture"), EnemyKey("castTargetHighlightStyle"), EnemyKey("nameplateHealAbsorbMode") }
local slantedKeys, roundedKeys = Bars.Expand({ "enemySlantedHealth" }), Bars.Expand({ "roundedHealth" })
local directionKeys = Bars.Expand({ "slantedDirection" })
assert(#slantedKeys > 1 and #roundedKeys > 1 and #directionKeys > 1, "the shape settings are not split by plate type")

-- A host with the preset target: no Bars scope, no section, no Nameplates switch on MSUF's Bars and Castbar pages;
-- "Apply slanted bars to all frames" reaches nameplates through the data-only target.
Bars.Register()
assert(next(callbacks.scopes) == nil and not callbacks.resolvers["MSUF_Suite.NameplateHealthTextures"],
    "a host with the preset target still got a Bars scope")
for _, key in ipairs(barKeys) do
    assert(not Bars.Target(key), "a host with the preset target still has a Bars page target for " .. key)
end
assert(not Bars.Target("enemySlantedHealth") and not Bars.Target(EnemyKey("roundedHealth")),
    "a host with the preset target still has a Slanted or Rounded section target")
local preset = assert(callbacks.presets.suite_nameplates, "the Suite registered no preset target")
assert(preset.getEnabled() == false)
local expected = {}
for _, key in ipairs(slantedKeys) do expected[key] = true end
assert(Same(Written(function() assert(preset.setEnabled(true)) end), expected),
    "the preset changed other keys than the Slanted switch of every plate type")
assert(preset.getEnabled() == true)
-- A saved profile can have both switches on. Applying the slant preset must change the visible shape.
store.enemyRoundedHealth, store.friendlyRoundedHealth = true, true
assert(not preset.getEnabled(), "the preset ignored a conflicting Rounded switch")
assert(Same(Written(function() assert(preset.setEnabled(true)) end), { enemyRoundedHealth = false }),
    "applying Slanted must clear only the conflicting rounding")
store.friendlyRoundedHealth = nil
store[slantedKeys[#slantedKeys]] = false
assert(preset.getEnabled() == false, "the preset read on while one plate type had Slanted off")
for key in pairs(expected) do expected[key] = false end
store[slantedKeys[#slantedKeys]] = true
assert(Same(Written(function() assert(preset.setEnabled(false)) end), expected))
assert(preset.getEnabled() == false)

-- The two resets of MSUF's Bars and Castbar pages are editor actions now: one question, one undo step, the same keys
-- and the same defaults.
local bar, castDefaults = Bars.BarDefaults(), Bars.CastDefaults()
assert(bar[EnemyKey("nativeHealthBackgroundTexture")] == "" and bar[EnemyKey("nativeFocusHealthFillTexture")] == ""
    and not bar[EnemyKey("nativeCastFillTexture")], "the bar reset lost or gained a texture")
for _, scope in ipairs(scopedKinds.List) do
    assert(bar[scopedKinds.Key(scope, "barsOverrideSaved")] == false, "the bar reset kept a saved first custom look")
end
assert(castDefaults[EnemyKey("nativeCastFillTexture")] == "" and not castDefaults[EnemyKey("nativeHealthFillTexture")])
for key in pairs(castDefaults) do assert(bar[key] == nil, key .. " is in both resets") end
assert(Bars.ConfirmReset("bars") and #confirmed == 1 and confirmed[1].key == "nameplate-bars-reset")
assert(Same(resets, bar) and callbacks.history.label == "Reset nameplate bars", "the bar reset wrote other keys")
assert(Bars.ConfirmReset("cast") and #confirmed == 2 and confirmed[2].key == "nameplate-cast-textures-reset")
assert(Same(resets, castDefaults) and callbacks.history.label == "Reset nameplate castbar textures")
assert((callbacks.refreshed or 0) == 2, "a reset did not refresh the editor")
combat = true
assert(not Bars.ConfirmReset("bars") and #confirmed == 2, "a reset ran in combat")
combat = false
assert(not Bars.ConfirmReset("nothing") and #confirmed == 2)

-- The links of the Fonts and Bars notes open the setting in the Nameplates editor.
Bars.LinkCastTarget(nil, nil, 0, 400, "style")
assert(callbacks.opened == EnemyKey("castTargetHighlightStyle"))
Bars.LinkAbsorbs(nil, nil, 0, 400, "style")
assert(callbacks.opened == EnemyKey("nameplateAbsorbMode"))
Bars.Link(nil, nil, 0, 400, "basics")
assert(callbacks.opened == EnemyKey("nativeHealthFillTexture"))
Bars.Link(nil, nil, 0, 400, "castbar", true)
assert(callbacks.opened == EnemyKey("nativeCastFillTexture"))

-- Old targets (saved searches, favourites, links) of the rows that left MSUF's Bars and Castbar pages open the editor.
local resolve = assert(callbacks.resolvers["MSUF_Suite.FormerNameplateBars"])
local healthKey, castKey, roundedKey = EnemyKey("nativeHealthFillTexture"), EnemyKey("nativeCastFillTexture"), EnemyKey("roundedHealth")
for _, key in ipairs({ healthKey, castKey, roundedKey }) do known[key] = true end
for _, id in ipairs({ "opt_bars:suite_nameplate_outline", "opt_castbar:suite_nameplate_cast_textures",
    "opt_bars:suite_nameplate_bars_note" }) do known[id] = true end
P.NameplatesSearchHost = { ResolveTarget = function(page, target) return page, target, { routed = true } end }
local saved = { settingKey = "msufsuite.nameplates." .. healthKey, sectionId = "suite_nameplate_health_textures" }
local page, target, route = resolve("opt_bars", saved)
assert(page == "suite_nameplates" and target.pageKey == "suite_nameplates" and target.settingKey == saved.settingKey and route.routed,
    "an old Bars setting target did not open the editor")
assert(saved.pageKey == nil, "a saved target was changed in place")
page, target = resolve("opt_bars", { controlId = P.Meta("opt_bars", "nameplates", healthKey, "setting",
    "suite_nameplate_health_textures").controlId })
assert(page == "suite_nameplates" and target.settingKey == "msufsuite.nameplates." .. healthKey and target.controlId == nil,
    "a favourite of a Bars control did not open its editor row")
page, target = resolve("opt_castbar", { controlId = P.Meta("opt_castbar", "nameplates", castKey, "setting",
    "suite_nameplate_cast_textures").controlId })
assert(page == "suite_nameplates" and target.settingKey == "msufsuite.nameplates." .. castKey,
    "a favourite of a Castbar control did not open its editor row")
page, target = resolve("opt_bars", { sectionId = "suite_nameplate_outline" })
assert(page == "suite_nameplates" and target.sectionId == "opt_bars:suite_nameplate_outline",
    "an old Bars section did not open its editor group")
page, target = resolve("opt_bars", { sectionId = "bars_rounded", settingKey = "msufsuite.nameplates." .. roundedKey })
assert(page == "suite_nameplates" and target.settingKey == "msufsuite.nameplates." .. roundedKey,
    "the old Rounded switch of Nameplates did not open the editor")
-- MSUF's own sections and settings of those pages are not ours to redirect.
assert(resolve("opt_bars", { sectionId = "bars_slanted", settingKey = "general.slantedBarsEnabled" }) == nil)
assert(resolve("opt_castbar", { sectionId = "castbar_interrupt_ready", settingKey = "general.castbarInterruptShake" }) == nil)
assert(resolve("opt_fonts", { settingKey = "msufsuite.nameplates." .. healthKey }) == nil)
assert(resolve("opt_bars", { settingKey = "msufsuite.nameplates.noSuchKey" }) == nil)

-- A host without the preset target (the 7.0 core) keeps the Bars scope.
state.hook, state.sharedSlanted, state.sharedRounded, callbacks.presets = false, true, true, {}
Bars.Register()
local scope = assert(callbacks.scopes.suite_nameplates, "a host without the preset target got no Bars scope")
assert(next(callbacks.presets) == nil and scope.slanted and scope.rounded)
assert(Bars.Target(EnemyKey("nativeHealthBackgroundTexture")).page == "opt_bars"
    and Bars.Target(EnemyKey("nameplateHealAbsorbMode")).section == "suite_nameplate_absorbs"
    and Bars.Target("enemySlantedHealth").section == "bars_slanted" and not Bars.Target(EnemyKey("nativeCastFillTexture")))
local pageDefaults = {}
P.Suite.Presets = { PageDefaults = function() return { nameplates = pageDefaults } end }
assert(scope.reset() and Same(resets, bar), "the Bars page reset wrote other keys than the editor reset")
pageDefaults[healthKey], pageDefaults[castKey] = "Custom Health", "Custom Cast"
assert(scope.reset() and resets[healthKey] == "Custom Health" and resets[castKey] == nil,
    "the Bars page reset ignored the active preset or reset castbar textures")
pageDefaults = {}
local everySlanted = {}
for _, key in ipairs(slantedKeys) do everySlanted[key] = true end
assert(scope.slanted.getEnabled() == false and Same(Written(function() scope.slanted.setEnabled(true) end), everySlanted),
    "the Slanted provider wrote other keys")
local Style = P.Suite.NameplateStyle
assert(scope.slanted.getDirection() == (Style.SlantedDirections[store[directionKeys[1]]] or "DEFAULT"))
local picked = {}
for _, key in ipairs(directionKeys) do picked[key] = 2 end
assert(Same(Written(function() assert(scope.slanted.setDirection(Style.SlantedDirections[2])) end), picked)
    and scope.slanted.getDirection() == Style.SlantedDirections[2])
local rounded = {}
for _, key in ipairs(roundedKeys) do rounded[key] = true end
for _, key in ipairs(slantedKeys) do rounded[key] = false end
assert(Same(Written(function() scope.rounded.setEnabled(true) end), rounded) and scope.rounded.getEnabled() == true,
    "applying Rounded must replace slants without changing cut directions")
-- The scope builds one note and one button.
local built = {}
P.LazySection = function(_, section, title, open, spec)
    built.section, built.title, built.open = section, title, open
    local body = {}
    spec.finish(body, spec.content(body))
    return body
end
P.HM = { GetSectionWidth = function() return 480 end }
P.Text = function(_, text) built.note = text return { GetStringHeight = function() return 14 end } end
P.Button = function(_, _, label, _, _, _, click, _, meta) built.button, built.click, built.meta = label, click, meta end
P.FinishBody = function(_, _, bottom) built.bottom = bottom end
scope.build({}, {})
assert(built.section == "suite_nameplate_bars_note" and built.title == "Nameplates" and built.open == true)
assert(built.note == "Nameplate bars are now set on the Nameplates page, next to the preview.")
assert(built.button == "Edit in Nameplates" and built.meta.sectionId == built.section and built.meta.kind == "action")
callbacks.selected = nil
built.click()
assert(callbacks.selected == "suite_nameplates", "the button did not open the Nameplates page")
local opened
P.NameplatesNav = { SelectPart = function(part, options) opened = part .. ":" .. options.tab end }
built.click()
assert(opened == "health:all", "the button did not select the Health bar part")
P.NameplatesNav = nil
-- The scope's resolver sends the sections it no longer builds to the note; MSUF's shared sections keep their route.
local hostResolve = assert(callbacks.resolvers["MSUF_Suite.NameplateHealthTextures"])
for _, section in ipairs({ "suite_nameplate_health_textures", "suite_nameplate_outline", "suite_nameplate_highlights",
    "suite_nameplate_absorbs", "suite_enemyStyle", "suite_friendlyNpcStyle" }) do
    local noted, note, noteRoute = hostResolve("opt_bars", { sectionId = section, settingKey = "msufsuite.nameplates.highlightFocus" })
    assert(noted == "opt_bars" and note.sectionId == built.section and note.pageKey == "opt_bars"
        and noteRoute.accordion["opt_bars:" .. built.section], "an old Bars section did not land on the note: " .. section)
end
local _, kept = hostResolve("opt_bars", { sectionId = "bars_rounded", settingKey = "msufsuite.nameplates." .. roundedKey })
assert(kept.sectionId == "bars_rounded", "the shared Rounded section lost its route")
assert(callbacks.extension == "suite_nameplates", "the shared Rounded section did not select the Nameplates entry")
assert(not hostResolve("opt_bars", { sectionId = "bars_outline" }) and not hostResolve("opt_castbar", { sectionId = "suite_nameplate_outline" }))
-- While the scope owns the Bars targets the editor redirect leaves them to it; Castbar targets still reach the editor.
assert(resolve("opt_bars", { settingKey = "msufsuite.nameplates." .. healthKey }) == nil)
assert(resolve("opt_castbar", { settingKey = "msufsuite.nameplates." .. castKey }) == "suite_nameplates")
-- A host that refuses the scope keeps no sections and no targets.
state.scopeTaken, callbacks.scopes = false, {}
Bars.Register()
assert(not Bars.Target(EnemyKey("nativeHealthBackgroundTexture")) and not Bars.Target("enemySlantedHealth"))
state.scopeTaken, state.hook = true, true

do
    local shared = true
    local selected
    local route
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", P.Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenuPages.lua"))("MSUF_Suite", P.Suite)
    -- The preset target goes to the host only when it has the hook; the answer says whether the host took it.
    local taken = {}
    local target = { getEnabled = function() end, setEnabled = function() end }
    local bridge = P.Suite.HostBridge
    assert(bridge.HasSlantedPresetTarget(P.M) == false and bridge.RegisterSlantedPresetTarget(P.M, "suite_nameplates", target) == false,
        "a host without the hook claimed the preset target")
    P.M.RegisterSlantedPresetTarget = function(key, value) taken[#taken + 1] = { key, value } return true end
    assert(bridge.HasSlantedPresetTarget(P.M) == true and bridge.RegisterSlantedPresetTarget(P.M, "suite_nameplates", target) == true
        and taken[1][1] == "suite_nameplates" and taken[1][2] == target, "the preset target did not reach the host hook")
    P.M.RegisterSlantedPresetTarget = function() return false end
    assert(bridge.RegisterSlantedPresetTarget(P.M, "suite_nameplates", target) == false, "a refused target read as taken")
    P.M.RegisterSlantedPresetTarget = nil
    bridge.OpenSharedAggroBorder({ SearchBridge = { OpenSearchTarget = function(page, _, _, _, path, target)
        assert(page == "opt_bars" and path.state.barsHighlightTab == "modes" and path.accordion["opt_bars:bars_highlight"])
        assert(path.general.hpPowerTextSelectedKey == "shared")
        route = target.controlId
    end } })
    assert(route == "menu2.opt.bars.global.highlight.border.mode.aggro.outline.mode")
    local config = { highlightAggro = false, highlightAggroOverride = false }
    local rules = P.catalog.nameplates.rules
    for _, key in ipairs(Bars.BarDetailKeys()) do rules[key] = { key = key, default = false } end
    P.catalog.nameplates.controlAvailable = function() return true end
    P.Get = function(_, key) return config[key] end
    P.Set = function(_, key, value) config[key] = value end
    P.SetMany = function(_, values)
        for key, value in pairs(values) do config[key] = value end
    end
    P.Text = function() return { GetStringHeight = function() return 14 end } end
    P.Button, P.AttachRuleColors, P.M.TrackRefresh = function() end, function() end, function() end
    bridge.SharedAggroBorderEnabled = function() return shared end
    bridge.HighlightPriorityRows = function() end
    P.Suite.NameplateStyle = private.NS.NameplateStyle
    P.RuleRows = function(_, _, controls)
        for _, rule in ipairs(controls) do
            if rule.key == EnemyKey("highlightAggro") then return { rows = { { id = rule.key, kind = "toggle" } } } end
        end
        return { rows = {} }
    end
    P.RuleGrid = function(_, _, _, _, _, y, _, _, _, _, built)
        if built and built.rows[1] then selected = built.rows[1] end
        return y - 24, {}
    end
    Bars.HighlightGrid({}, {}, { EnemyKey("highlightAggro") }, 0, 400)
    assert(selected and selected.kind == "dropdown" and selected.get() == 1 and selected.values()[1].text == "Shared (On)")
    selected.set(3)
    assert(selected.get() == 3 and not config[EnemyKey("highlightAggro")])
    selected.set(2)
    assert(selected.get() == 2 and config[EnemyKey("highlightAggro")])
    shared = false
    selected.set(1)
    assert(selected.get() == 1 and selected.values()[1].text == "Shared (Off)", "the control must reflect Shared again")
end
do
    private.NS.Finite = function(value) return type(value) == "number" end
    local path = os.getenv("SUITE_CAST_APPEARANCE_OVERRIDE") or root .. "/MSUF_Suite_Nameplates/CastAppearance.lua"
    assert(loadfile(path))("Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/CastOutline.lua"))("Nameplates", private)
    local heightReads, sparkReads, sparkWrites = 0, 0, 0
    local spark = { height = 12, alpha = 1 }
    function spark:GetHeight() sparkReads = sparkReads + 1 return self.height end
    function spark:SetHeight(value) sparkWrites = sparkWrites + 1 self.height = value end
    function spark:GetAlpha() return self.alpha end
    function spark:SetAlpha(value) self.alpha = value end
    function spark:IsShown() return self.shown == true end
    cast.Spark = spark
    cast.visible = true
    function cast:IsVisible() return self.visible end
    function cast:GetHeight() heightReads = heightReads + 1 return self.height end
    function cast:IsProtected() return self.protected == true end
    function cast:GetReverseFill() return self.reverseFill == true end
    function cast:SetReverseFill(value) self.reverseFill = value end
    function cast:ShowSpark() self.Spark.shown = true end
    function cast:HideSpark() self.Spark.shown = false end
    function cast:HandleCastStart(empowered) self.reverseChanneling = empowered end
    T.RestoreAll()
    local style = { showSpark = true, reverseFill = false, sparkOverflow = false }
    ConfigureTextures({}, style)

    cast.height, spark.height = 9, 12
    T.PaintAdded(uf, function(frame)
        assert(heightReads == 0 and sparkReads == 0, "a recycled castbar was measured before its final layout")
        cast.height, spark.height = 16, 14
        T.OnLayout(frame)
        assert(heightReads == 0 and sparkReads == 0, "an inner layout measured a castbar before the plate paint ended")
        cast:HandleCastStart(false)
    end)
    assert(heightReads == 1 and sparkReads == 1 and sparkWrites == 1 and spark.height == 16,
        "a recycled castbar did not size the Spark once from its final height")
    for _ = 1, 100 do cast:ShowSpark() end
    cast:HandleCastStart(true)
    assert(spark.height == 14, "Empower lost the native Spark height saved after layout")
    cast:HandleCastStart(false)
    assert(spark.height == 16 and heightReads == 1 and sparkReads == 1)
    T.Restore(uf)
    assert(spark.height == 14)

    heightReads, sparkReads, sparkWrites, cast.visible = 0, 0, 0, false
    T.PaintAdded(uf, function(frame)
        cast.height, spark.height = 17, 14
        T.OnLayout(frame)
    end)
    cast:ShowSpark()
    T.Restore(uf)
    assert(heightReads == 0 and sparkReads == 0 and sparkWrites == 0,
        "a plate that never cast was sized or had its Spark geometry restored")
    T.PaintAdded(uf, function() cast.height = 19 end)
    cast.visible = true
    cast:OnShow()
    assert(heightReads == 1 and sparkReads == 1 and sparkWrites == 1 and spark.height == 19)
    cast.visible = false
    cast:OnHide()
    cast.visible = true
    cast:OnShow()
    assert(heightReads == 1 and sparkReads == 1 and sparkWrites == 1,
        "a second visible cast with the same layout reread geometry")
    T.Restore(uf)

    -- The native layout is final when the Suite geometry pass has no work.
    heightReads, sparkReads, cast.height = 0, 0, 18
    T.Paint(uf, function() assert(heightReads == 0 and sparkReads == 0) end)
    assert(heightReads == 1 and sparkReads == 1 and spark.height == 18)
    T.Restore(uf)

    heightReads, sparkReads, cast.height = 0, 0, 20
    T.Paint(uf, function()
        combat, cast.protected = true, true
    end)
    assert(heightReads == 0 and sparkReads == 0 and events.PLAYER_REGEN_ENABLED,
        "a protected final layout sampled height or lost its replay")
    cast.height = 21
    EndCombat()
    assert(heightReads == 1 and sparkReads == 1 and spark.height == 21)
    T.Restore(uf)

    heightReads, sparkReads, cast.height = 0, 0, 22
    T.Paint(uf, function() spark.height = "secret" end)
    assert(heightReads == 1 and sparkReads == 1 and spark.height == "secret")
    spark.height = 14
    T.Apply(uf)
    assert(heightReads == 2 and sparkReads == 2 and spark.height == 22,
        "a withheld Spark height left the recycled plate marked as complete")
    T.Restore(uf)

    -- Kick Ready consumes the fill direction inside the presentation pass.
    style = { showSpark = true, reverseFill = true }
    ConfigureTextures({}, style)
    heightReads, sparkReads, cast.protected, spark.shown = 0, 0, false, false
    T.Paint(uf, function(frame)
        assert(cast:GetReverseFill() and heightReads == 0 and sparkReads == 0)
        T.Restore(frame)
    end)
    assert(not cast:GetReverseFill() and heightReads == 0 and sparkReads == 0,
        "a lease released during paint retained its pending Spark work")
    ConfigureTextures({})
end
do
    T.RestoreAll()
    ConfigureTextures({ nativeCastBackgroundTexture = "hiddenBack" })
    cast.visible = false
    local bg = cast.Background
    bg:SetAtlas("ui-castingbar-background")
    local writes = bg.writes
    T.Apply(uf)
    T.OnAnchors(uf)
    T.Restore(uf)
    assert(bg.writes == writes and bg.atlas == "ui-castingbar-background",
        "a plate released without a cast changed its background")

    T.Apply(uf)
    ConfigureTextures({ nativeCastBackgroundTexture = "latestBack" })
    T.Apply(uf)
    assert(bg.writes == writes)
    cast.visible = true
    cast:OnShow()
    assert(bg.path == "latestBack" and bg.writes == writes + 1 and bg.tint[1] == .16,
        "the first visible cast missed its latest texture and tint")
    cast:OnShow()
    assert(bg.writes == writes + 1, "an unchanged cast reapplied its background")

    cast.visible = false
    bg:SetAtlas("ui-castingbar-background")
    T.OnAnchors(uf)
    assert(bg.writes == writes + 1, "a hidden Blizzard rebuild applied the background immediately")
    cast.visible, bg.locked, combat = true, true, true
    cast:OnShow()
    assert(bg.writes == writes + 1 and events.PLAYER_REGEN_ENABLED, "a denied first show lost its replay")
    bg.locked = false
    EndCombat()
    assert(bg.path == "latestBack" and bg.writes == writes + 2)
    cast.visible = false
    T.OnAnchors(uf)
    bg.locked, combat = true, true
    T.Restore(uf)
    assert(bg.path == "latestBack" and events.PLAYER_REGEN_ENABLED, "a blocked release forgot its owned background")
    cast.visible = true
    cast:OnShow()
    assert(bg.writes == writes + 2, "a released background's show hook wrote a texture")
    bg.locked = false
    EndCombat()
    assert(bg.atlas == "ui-castingbar-background", "release lost the native background")

    cast.visible, cast.protected = false, true
    T.Apply(uf)
    assert(bg.path == "latestBack", "a protected first cast was left unprepared out of combat")
    T.Restore(uf)
    cast.visible, cast.protected = true, false
    ConfigureTextures({})
end
do
    -- Castbar add/remove preserves immediate outline & spark ownership, skips inactive
    -- CastTextStyle/CastGlowStyle calls, avoids duplicate TargetState NativeAlpha calls,
    -- and avoids reverse-fill reads on Restore when fill direction was never changed.
    T.RestoreAll()
    local borderWrites, targetReads, targetWrites, dirReads, textCalls, glowCalls = 0, 0, 0, 0, 0, 0
    local savedBorder, savedTarget, savedDir = cast.Border, cast.CastTargetIndicator, cast.GetReverseFill
    local savedTextStyle, savedGlowStyle = private.CastTextStyle, private.CastGlowStyle
    local savedPixelUtil = PixelUtil
    PixelUtil = PixelUtil or { GetNearestPixelSize = function(v) return v end, SetPoint = function() end }
    local border = { alpha = 1 }
    function border:GetAlpha() return self.alpha end
    function border:SetAlpha(a) borderWrites = borderWrites + 1 self.alpha = a end
    local targetInd = { alpha = 1 }
    function targetInd:GetAlpha() targetReads = targetReads + 1 return self.alpha end
    function targetInd:SetAlpha(a) targetWrites = targetWrites + 1 self.alpha = a end
    cast.Border, cast.CastTargetIndicator = border, targetInd
    function cast:GetIsHighlightedCastTarget() return false end
    function cast:SetIsHighlightedCastTarget() end
    function cast:GetEffectiveScale() return 1 end
    function cast:GetReverseFill() dirReads = dirReads + 1 return self.reverseFill == true end
    local savedCreateTexture = cast.CreateTexture
    if not cast.CreateTexture then
        function cast:CreateTexture()
            local tex = Region()
            function tex:SetColorTexture() end
            function tex:SetDrawLayer() end
            function tex:SetShown(v) self.shown = v and true or false end
            function tex:Show() self.shown = true end
            function tex:Hide() self.shown = false end
            function tex:ClearAllPoints() end
            function tex:SetPoint() end
            function tex:SetSize() end
            function tex:SetWidth() end
            function tex:SetHeight() end
            return tex
        end
    end
    private.CastTextStyle = {
        Apply = function() textCalls = textCalls + 1 return true end,
        Restore = function() textCalls = textCalls + 1 return true end,
    }
    private.CastGlowStyle = {
        Apply = function() glowCalls = glowCalls + 1 return true end,
        Restore = function() glowCalls = glowCalls + 1 return true end,
    }

    local style = {
        outlineSize = 2, outlineR = 0, outlineG = 0, outlineB = 0, outlineA = 1,
        targetHighlight = true, showSpark = false, reverseFill = false,
    }
    ConfigureTextures({}, style)
    cast.visible, cast.protected, cast.reverseFill = false, false, false

    local finishes, onLayout = 0, T.OnLayout
    T.OnLayout = function(...) finishes = finishes + 1 return onLayout(...) end
    T.PaintAdded(uf, function() end)
    T.OnLayout = onLayout
    assert(finishes == 0, "a hidden Spark waited for the end of the plate paint")
    assert(border.alpha == 0 and targetInd.alpha == 0 and cast.Spark.alpha == 0,
        "Add must keep immediate CastOutline and Spark ownership")
    local addDirReads = dirReads
    T.Restore(uf)
    assert(border.alpha == 1 and targetInd.alpha == 1 and cast.Spark.alpha == 1,
        "Restore must fully restore CastOutline and Spark")
    print(("Cast cycle: borderWrites=%d targetReads=%d targetWrites=%d dirReads=%d(%d on add) text=%d glow=%d"):format(
        borderWrites, targetReads, targetWrites, dirReads, addDirReads, textCalls, glowCalls))
    assert(textCalls == 0 and glowCalls == 0,
        "inactive CastTextStyle or CastGlowStyle was called when disabled")
    assert(dirReads == addDirReads,
        "Restore reread GetReverseFill when fill direction was never changed")
    assert(targetReads == 1 and targetWrites == 2,
        "TargetState duplicated NativeAlpha probes on CastTargetIndicator")

    -- One access query of the castbar answers its whole bind or release. A
    -- native fill change runs foreign hooks, so the castbar is asked again.
    local queries, blockedAccess, castAccess = 0, uf.CanBeAccessedInContext, cast.CanBeAccessedInContext
    function cast:CanBeAccessedInContext() queries = queries + 1 return not self.denied end
    T.PaintAdded(uf, function() end)
    assert(queries == 1 and border.alpha == 0, "a castbar bind asked for access " .. queries .. " times")
    queries = 0
    T.Restore(uf)
    assert(queries == 1 and border.alpha == 1, "a castbar release asked for access " .. queries .. " times")
    ConfigureTextures({ nativeCastFillTexture = "cast" }, style)
    cast.barType = "standard"
    hooksecurefunc(cast, "SetStatusBarTexture", function(self) self.denied = true end)
    T.PaintAdded(uf, function() end)
    assert(border.alpha == 1, "a castbar denied by its fill change was still styled")
    cast.denied = nil
    ConfigureTextures({}, style)
    T.Apply(uf)
    cast.denied = nil
    T.Apply(uf, true)
    assert(border.alpha == 0, "a denied castbar was not styled by the next paint")

    -- A border denied in combat keeps its alpha for the end of combat.
    uf.CanBeAccessedInContext = function() return true end
    function border:CanBeAccessedInContext() return not self.locked end
    combat, border.locked = true, true
    T.Restore(uf)
    assert(border.alpha == 0 and targetInd.alpha == 1 and cast.Spark.alpha == 1 and events.PLAYER_REGEN_ENABLED,
        "a denied border stopped the release of the other regions or lost its replay")
    border.locked = false
    EndCombat()
    assert(border.alpha == 1, "the end of combat did not give the border back")
    uf.CanBeAccessedInContext, cast.CanBeAccessedInContext = blockedAccess, castAccess

    cast.visible, cast.protected = true, false
    cast.Border, cast.CastTargetIndicator, cast.GetReverseFill = savedBorder, savedTarget, savedDir
    cast.CreateTexture, PixelUtil = savedCreateTexture, savedPixelUtil
    private.CastTextStyle, private.CastGlowStyle = savedTextStyle, savedGlowStyle
    ConfigureTextures({})
end
do
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/SlantedHealth.lua"))("Nameplates", private)
    function cast:CreateMaskTexture()
        local mask = Region()
        function mask:SetAllPoints(owner) self.owner = owner end
        return mask
    end
    local bridge, config = private.NS.HostBridge, { look = 3, nativeCastFillTexture = "cast" }
    local read = bridge.CurrentFrameProfile
    local profile = { general = {}, bars = { slantedBarsEnabled = true, slantedCastbars = true } }
    bridge.CurrentFrameProfile = function() return profile end
    local style = assert(T.SharedCastbar(config))
    assert(style.slanted and T.SharedCastbar({ look = 2 }) == nil)
    profile.bars.slantedBarsEnabled = false
    assert(not T.SharedCastbar(config, style).slanted)
    bridge.CurrentFrameProfile = read
    ConfigureTextures(config, { slanted = style.slanted, outlineSize = 0 })
    T.Apply(uf)
    local before = fill
    assert(before.mask and before.mask.owner == cast and before.mask == cast.Background.mask)
    cast.swapFill = true
    cast:UpdateBarFillTexture(false)
    assert(before ~= fill and not before.mask and fill.mask == cast.Background.mask,
        "the native fill swap detached the slant from an active cast")
    T.Restore(uf)
    assert(not fill.mask and not cast.Background.mask)
    ConfigureTextures({})
end
do
    local style = private.NS.NameplateStyle
    local config = { look = 3, nativeHealthFillTexture = "sharedFill", nativeHealthBackgroundTexture = "sharedBack",
        neutralNativeHealthFillTexture = "neutralFill", neutralNativeHealthBackgroundTexture = "",
        neutralBarsOverride = true, neutralOutlineMode = 3, neutralBorderSize = 4,
        friendlyNpcBarsOverride = true, friendlyNpcOutlineMode = 2 }
    local function Configure() ConfigureTextures(config) end
    Configure()
    private.UnitKinds[uf] = "neutralNpc"
    T.Apply(uf)
    assert(health.barTexture.path == "neutralFill" and not health.bgTexture.path)
    assert(private.NS.NameplateKinds.Views.neutral.enemyBorderSize == 4 and config.enemyBorderSize == nil)
    local writes = health.barTexture.writes
    Configure()
    T.Apply(uf)
    assert(health.barTexture.writes == writes, "unchanged scoped settings rewrote a plate")
    private.UnitKinds[uf] = "enemyNpc"
    T.Apply(uf)
    assert(health.barTexture.path == "sharedFill" and health.bgTexture.path == "sharedBack",
        "the enemy plate inherited the neutral texture after its reaction changed")
    private.UnitKinds[uf] = "friendlyNpc"
    T.Apply(uf)
    assert(health.barTexture.path == "sharedFill" and not health.bgTexture.path,
        "the friendly NPC lost its native outline")
    private.UnitKinds[uf] = "friendlyPlayer"
    T.Apply(uf)
    assert(health.bgTexture.path == "sharedBack", "a friendly player inherited the NPC outline")
    config.neutralLook = 2
    Configure()
    assert(not private.NS.NameplateKinds.Skinned.neutral and private.NS.NameplateKinds.Skinned.enemy,
        "the Blizzard look affected another scope")
    private.UnitKinds[uf] = nil
    T.Restore(uf)
    ConfigureTextures({})
end
do
    local shapeChecks, paints, bound, fitted = 0, 0, nil, 0
    local visual = {}
    private.SlantedHealth = {
        Configure = function() end,
        plans = { enemy = { enabled = true }, neutral = { enabled = true }, friendly = {}, friendlyNpc = {} },
        enabled = true,
        OnLayout = function() fitted = fitted + 1 end,
        Apply = function(_, _, styled, _, _, visuals)
            shapeChecks = shapeChecks + 1
            bound = styled and visuals and visuals[health] or nil
            return true
        end,
    }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/PlateTextureRegions.lua"))("Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Textures.lua"))("Nameplates", private)
    local textures = private.Textures
    textures.Bind({ [health] = visual })
    textures.Configure(Views({ look = 3 }), {})
    local function Paint() paints = paints + 1 end
    textures.Paint(uf, Paint)
    assert(shapeChecks == 1 and bound == visual, "texture setup missed the cached Slanted visual")
    for _ = 1, 100 do textures.Paint(uf, Paint) end
    assert(shapeChecks == 1 and paints == 101, "warm texture paint entered Slanted setup")
    combat = true
    textures.RetryShape(uf)
    assert(events.PLAYER_REGEN_ENABLED and shapeChecks == 1, "a deferred visual mask was lost")
    EndCombat()
    assert(shapeChecks == 2 and bound == visual, "combat replay did not rebind the cached Slanted visual")
    textures.Restore(uf)
    assert(shapeChecks == 3 and not bound, "Slanted texture release was skipped")

    -- A slanted bar is fitted at the end of a new lease, also while the castbar style hides its Spark.
    local appearance, hiddenSpark = private.CastAppearance, { showSpark = false }
    fitted = 0
    local function Done() return true end
    private.CastAppearance = { Apply = Done, Restore = Done, OnLayout = function() end }
    local styles = setmetatable({}, { __index = function() return hiddenSpark end })
    textures.Configure(Views({ look = 3 }), styles)
    textures.Paint(uf, Paint)
    assert(fitted == 1, "a hidden Spark skipped the final fit of a slanted bar")
    textures.Restore(uf)
    -- Another plate type still uses the slant, so the global enabled flag stays set.
    local plan = private.SlantedHealth.plans[private.PlateScope(uf)]
    plan.enabled = false
    textures.Configure(Views({ look = 3 }), styles)
    textures.Paint(uf, Paint)
    assert(fitted == 1, "a plain bar with a hidden Spark ran a final layout pass")
    textures.Restore(uf)
    plan.enabled = true
    textures.Configure(Views({ look = 3 }), {})
    textures.Paint(uf, Paint)
    assert(fitted == 2, "a slanted health bar without cast styling lost its final fit")
    textures.Restore(uf)
    private.CastAppearance = appearance
end
do
    -- Context caches one timer handle per callback identity.
    local bridge = private.NS.HostBridge
    local bars, castbar, shape = bridge.ObserveSharedNameplateBars, bridge.ObserveSharedCastbarStyle, bridge.ObserveSharedNameplateShape
    bridge.ObserveSharedNameplateBars, bridge.ObserveSharedCastbarStyle = nil, nil
    local observers = {}
    bridge.ObserveSharedNameplateShape = function(callback) observers[#observers + 1] = callback end
    local context = { timers = {} }
    function context:Coalesce(_, callback)
        local job = self.timers[callback]
        if not job then
            job = { requests = 0 }
            function job:Request() self.requests = self.requests + 1 end
            self.timers[callback] = job
        end
        return job
    end
    local module = { active = true, context = context }
    local job
    for _ = 1, 20 do
        T.ObserveHostStyles(module)
        job = job or module.barShapeJob
        assert(module.barShapeJob == job, "re-observing host shape created another coalesced job")
    end
    local handles = 0
    for _ in pairs(context.timers) do handles = handles + 1 end
    assert(handles == 1 and #observers == 20, "shape observation retained per-enable timer callbacks")
    observers[#observers]()
    assert(job.requests == 1, "an active host shape change did not request its job")
    module.active = false
    observers[#observers]()
    assert(job.requests == 1, "a disabled nameplate module requested a shape repaint")
    bridge.ObserveSharedNameplateBars, bridge.ObserveSharedCastbarStyle, bridge.ObserveSharedNameplateShape = bars, castbar, shape
end
print("Nameplate textures: native fills and backgrounds, scoped appearance, cast states, release and restriction passed")
