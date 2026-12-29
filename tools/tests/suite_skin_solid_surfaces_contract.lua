-- Solid backgrounds contract using real WoW Texture semantics:
-- 1) SetVertexColor(r, g, b, a) shares the texture's single alpha channel with SetAlpha/GetAlpha.
-- 2) SetGradient(dir, from, to) persists across subsequent SetVertexColor calls until replaced.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message) assert(value, message); checks = checks + 1 end
local function Near(actual, expected, message)
    Check(type(actual) == "number" and math.abs(actual - expected) < 0.0005,
        (message or "mismatch") .. " (got " .. tostring(actual) .. ", expected " .. tostring(expected) .. ")")
end
local function Noop() end

wipe = function(t) for k in pairs(t) do t[k] = nil end end
local secret = {}
issecretvalue = function(v) return v == secret end
securecallfunction = function(cb, ...) return cb(...) end
hooksecurefunc = function(target, name, cb)
    if cb == nil then target, name, cb = _G, target, name end
    local orig = assert(target[name])
    target[name] = function(...) orig(...) cb(...) end
end
InCombatLockdown = function() return false end
Enum = { UITextureSliceMode = { Stretched = 1 } }
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
local pendingTimers = {}
C_Timer = {
    After = function(_, cb) pendingTimers[#pendingTimers + 1] = cb end,
}
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
local function FlushRegistry()
    while #pendingTimers > 0 do
        local batch = pendingTimers
        pendingTimers = {}
        for index = 1, #batch do batch[index]() end
    end
end

-- Real-client Texture semantics: SetVertexColor writes region alpha, SetAlpha overwrites
-- vertex alpha, and SetGradient multiplies its corner alphas by region alpha until replaced.
local function ClientTexture()
    local region = { alpha = 1, shown = true, color = { 1, 1, 1, 1 }, gradFrom = nil, gradTo = nil, solid = nil }
    for _, method in ipairs({ "SetTexture", "ClearTextureSlice", "SetTextureSliceMargins",
        "SetTextureSliceMode", "SetDrawLayer", "SetSnapToPixelGrid", "SetTexelSnappingBias",
        "SetTexCoord", "ClearAllPoints", "SetPoint", "SetAllPoints", "SetSize", "SetWidth", "SetHeight" }) do
        region[method] = Noop
    end
    function region:SetDrawLayer(layer, level) self.layer, self.level = layer, level end
    function region:SetTexture(asset) self.asset = asset end
    function region:AddMaskTexture(mask) self.mask = mask end
    function region:SetTextureSliceMargins(left) self.margin = left end
    function region:SetDesaturated(on) self.desaturated = on end
    function region:SetVertexColor(r, g, b, a)
        self.color[1], self.color[2], self.color[3], self.color[4] = r, g, b, a or 1
        self.alpha = a or 1
    end
    function region:GetVertexColor() return self.color[1], self.color[2], self.color[3], self.alpha end
    function region:SetAlpha(a)
        self.alpha = a
        self.color[4] = a
    end
    function region:GetAlpha() return self.alpha end
    function region:SetGradient(_, from, to)
        self.gradFrom, self.gradTo = from, to
    end
    function region:SetColorTexture(r, g, b, a)
        self.solid = { r, g, b, a or 1 }
        self.alpha = a or 1
    end
    function region:EffectiveAlpha()
        if self.gradFrom and self.gradTo then
            return math.min(self.gradFrom.a, self.gradTo.a) * self.alpha
        end
        return self.alpha
    end
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetShown(v) self.shown = v == true end
    function region:IsShown() return self.shown end
    return region
end

local created = {}
local function Frame(kind, parent, name)
    local frame = { kind = kind or "Frame", parent = parent, name = name, shown = true, enabled = true,
        scripts = { OnShow = Noop, OnHide = Noop }, hooks = {}, events = {}, textures = {} }
    function frame:IsForbidden() return false end
    function frame:IsProtected() return false, false end
    function frame:GetObjectType() return self.kind end
    function frame:GetName() return self.name end
    function frame:GetParent() return self.parent end
    function frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function frame:IsShown() return self.shown end
    function frame:IsEnabled() return self.enabled end
    function frame:HasScript(ev) return ev == "OnShow" or ev == "OnHide" end
    function frame:SetScript(ev, cb) self.scripts[ev] = cb end
    function frame:GetScript(ev) return self.scripts[ev] end
    function frame:HookScript(ev, cb)
        self.hooks[ev] = self.hooks[ev] or {}
        self.hooks[ev][#self.hooks[ev] + 1] = cb
    end
    function frame:Fire(ev, ...)
        if self.scripts[ev] then self.scripts[ev](self, ...) end
        for _, cb in ipairs(self.hooks[ev] or {}) do cb(self, ...) end
    end
    function frame:Hide() self.shown = false; self:Fire("OnHide") end
    function frame:Show()
        local was = self.shown; self.shown = true
        if not was then self:Fire("OnShow") end
    end
    function frame:RegisterEvent(ev) self.events[ev] = true end
    function frame:UnregisterEvent(ev) self.events[ev] = nil end
    function frame:CreateMaskTexture()
        self.maskCount = (self.maskCount or 0) + 1
        return ClientTexture()
    end
    function frame:CreateTexture(_, layer, _, level)
        local tex = ClientTexture()
        tex.layer, tex.level = layer, level
        self.textures[#self.textures + 1] = tex
        return tex
    end
    function frame:AttachTexture() return self:CreateTexture() end
    function frame:SetSize() end
    function frame:SetPoint() end
    function frame:ClearAllPoints() end
    function frame:SetAllPoints() end
    function frame:SetMouseMotionEnabled() end
    function frame:IsMouseMotionEnabled() return false end
    return frame
end

UIParent = Frame("Frame", nil)
CreateFrame = function(kind, _, parent)
    local f = Frame(kind, parent)
    created[#created + 1] = f
    return f
end

local NS = {
    path = "",
    Client = { isForever = arg[2] == "Forever", isMainline = arg[2] ~= "Forever" },
    IsCombatLocked = InCombatLockdown,
    CombatGate = { RunOrDefer = function(_, callback) callback() end },
    BlizzardYellow = { TrackFrame = Noop },
    ContentMotion = { InstantOpening = function() return false end, IsWindow = function() return false end,
        HasOpeningFade = function() return false end },
}
local function Load(file)
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end

Load("Core/Defaults.lua")
Load("Core/DefaultsLooks.lua")
NS.DB = NS.CopyValue(NS.Defaults)
Load("../tools/fixtures/appearance_safety.lua")
local media = { background = { Wood = "wood.blp" }, statusbar = { Wood = "linen.tga" } }
local lib = { Register = Noop, RegisterCallback = Noop }
function lib:Fetch(kind, name, strict)
    Check(strict, "texture lookup silently substituted a different asset")
    return media[kind] and media[kind][name]
end
function lib:List(kind) return { "Wood" } end
LibStub = function() return lib end
Load("Core/SharedMedia.lua")
Load("Core/Registry.lua")
Load("Core/Theme.lua")
Load("Rendering/Geometry.lua")
Load("Rendering/Surface.lua")
Load("Rendering/Motion.lua")
Load("Rendering/SurfaceMotion.lua")
Load("Rendering/PaletteMotion.lua")
Load("Rendering/PublicMenuStyle.lua")

local clock = created[1]
local function Tick(n)
    for _ = 1, n or 30 do
        local cb = clock:GetScript("OnUpdate")
        if cb then cb(clock, 0.016) end
    end
end

-- 0) The first change between two flat looks moves the opacity into the gradient corners: a window
-- without an opening fade of its own must not apply it a second time when it opens again.
do
    local shell = Frame("Frame", UIParent, "WorldMapFrame")
    local state = NS.Surface.Attach(shell, { role = "shell", radius = 8, inset = 0 })
    Near(state.fill:EffectiveAlpha(), 0.92, "Clean Modern shell baseline")
    Check(NS.Theme.ApplyLook("modernUI2010"), "failed to change the look")
    FlushRegistry()
    Tick()
    Near(state.fill:EffectiveAlpha(), 0.82, "the changed look settled off its opacity")
    for _ = 1, 2 do
        shell:Hide() shell:Show() Tick()
        Near(state.fill:EffectiveAlpha(), 0.82, "a reopened shell applied its opacity twice")
    end
    Check(NS.Theme.ApplyLook("cleanModern"), "failed to change the look back")
    FlushRegistry()
    Tick()
    shell:Hide() shell:Show() Tick()
    Near(state.fill:EffectiveAlpha(), 0.92, "a reopened shell applied the factory look's opacity twice")
end

-- 0b) The palette fade ends at what the surface paints: WoW Forever tints a nested panel instead of filling it.
do
    local shell = Frame("Frame", UIParent, "FriendsFrame")
    local inset = Frame("Frame", shell)
    NS.Surface.Attach(shell, { role = "shell", radius = 8, inset = 0 })
    local panel = NS.Surface.Attach(inset, { role = "panel", radius = 8, inset = 0 })
    for _, look in ipairs({ "foreverGlass", "modernUI2010", "cleanModern" }) do
        Check(NS.Theme.ApplyLook(look), "failed to apply " .. look)
        FlushRegistry()
        Tick()
        local faded = panel.fill:EffectiveAlpha()
        NS.Surface.Refresh(inset)
        Near(faded, panel.fill:EffectiveAlpha(), look .. ": a nested panel's fade ended at another opacity than its paint")
        Check(not NS.Client.isForever or faded < .4, look .. ": a nested panel on WoW Forever is not a tint")
    end
end

-- 1) ModernUI2010 (non-gradient, shell=0.82, popup=0.94): SurfaceMotion must not pin old alphas.
Check(NS.Theme.ApplyLook("modernUI2010"), "failed to apply modernUI2010")
FlushRegistry()

local achievement = Frame("Frame", UIParent, "AchievementFrame")
local settings = Frame("Frame", UIParent, "SettingsPanel")
local editPopup = Frame("Frame", UIParent, "EditModeSystemSettingsDialog")
local worldMap = Frame("Frame", UIParent, "WorldMapFrame")
local questLog = Frame("Frame", worldMap, "QuestMapFrame")
local staticPopup = Frame("Frame", UIParent, "StaticPopup1")
local softerAddon = Frame("Frame", UIParent, "ThirdPartyAddonFrame")

local sAch = NS.Surface.Attach(achievement, { role = "shell", radius = 8, inset = 0 })
local sSet = NS.Surface.Attach(settings, { role = "shell", radius = 8, inset = 0 })
local sEdit = NS.Surface.Attach(editPopup, { role = "popup", radius = 8, inset = 0 })
local sMap = NS.Surface.Attach(worldMap, { role = "shell", radius = 8, inset = 0 })
local sQuestLog = NS.Surface.Attach(questLog, { role = "panel", radius = 8, inset = 0, keepGlassFill = false })
local sPopup = NS.Surface.Attach(staticPopup, { role = "popup", radius = 8, inset = 0 })
local sSoft = NS.Surface.Attach(softerAddon, { role = "shell", fillAlphaScale = 0.65, solidScope = "addons" })

Check(sAch.solidScope == "windows", "achievement scope should be windows")
Check(sSet.solidScope == "options", "settings scope should be options")
Check(sEdit.solidScope == "options", "edit mode popup scope should be options")
Check(sMap.solidScope == "mapQuests", "world map scope should be mapQuests")
Check(sQuestLog.solidScope == "mapQuests", "quest log scope should be mapQuests")
Check(sPopup.solidScope == "popups", "static popup scope should be popups")
Check(sSoft.solidScope == "addons", "addon frame scope should be addons")

Near(sAch.fill:EffectiveAlpha(), 0.82, "achievement glass shell baseline")
Near(sSet.fill:EffectiveAlpha(), 0.82, "settings glass shell baseline")
Near(sEdit.fill:EffectiveAlpha(), 0.94, "edit mode popup glass baseline")
Near(sMap.fill:EffectiveAlpha(), 0.82, "world map glass shell baseline")
Check(not sQuestLog.fill:IsShown(), "QuestMapFrame fill must stay hidden under Glass compositing")
Near(sSoft.fill:EffectiveAlpha(), 0.82 * 0.65, "fillAlphaScale baseline")

-- Cold button paint never needs to walk up the window while solids are off.
local ownedButton = Frame("Button", settings, "MenuButton")
local parentReads = 0
function ownedButton:GetParent() parentReads = parentReads + 1 return self.parent end
ownedButton.SetHighlightTexture, ownedButton.SetPushedTexture, ownedButton.SetDisabledTexture = Noop, Noop, Noop
local owned = assert(NS.Surface.SkinOwnedButton(ownedButton, { role = "button", ownedArt = true }))
Check(parentReads == 0, "glass button walked parents to classify its solid fill")

-- Toggle Solid backgrounds ON: every shell, popup, QuestMapFrame, and fillAlphaScale surface becomes 1.0.
Check(NS.Theme.SetAppearance("solidSurfaces", true), "enable solidSurfaces failed")
FlushRegistry()
Tick()

Check(owned.solidScope == "options" and parentReads > 0, "solid button missed its settings scope")
ownedButton.parent = worldMap
NS.Surface.Refresh(ownedButton)
Check(owned.solidScope == "mapQuests", "solid button retained its previous window scope")

Near(sAch.fill:EffectiveAlpha(), 1, "achievement shell stayed translucent with solidSurfaces")
Near(sSet.fill:EffectiveAlpha(), 1, "settings shell stayed translucent with solidSurfaces")
Near(sEdit.fill:EffectiveAlpha(), 1, "edit mode popup stayed translucent with solidSurfaces")
Near(sMap.fill:EffectiveAlpha(), 1, "world map shell stayed translucent with solidSurfaces")
Check(sQuestLog.fill:IsShown(), "QuestMapFrame fill must show when solidSurfaces is enabled")
Near(sQuestLog.fill:EffectiveAlpha(), 1, "QuestMapFrame panel fill must be 1.0 when solid")
Near(sSoft.fill:EffectiveAlpha(), 1, "fillAlphaScale surface stayed translucent with solidSurfaces")

-- Re-opening windows after solidSurfaces=true must settle back to 1.0 (not stale 0.82/0.94).
achievement:Hide(); achievement:Show(); Tick()
editPopup:Hide(); editPopup:Show(); Tick()
Near(sAch.fill:EffectiveAlpha(), 1, "achievement reveal settled below 1.0")
Near(sEdit.fill:EffectiveAlpha(), 1, "edit popup reveal settled below 1.0")

-- 2) PaletteMotion: switching looks while solidSurfaces=true must never dip fill alpha below 1.0.
Check(NS.Theme.ApplyLook("foreverGlass"), "apply foreverGlass with solidSurfaces failed")
FlushRegistry()
Tick(2)
Near(sAch.fill:EffectiveAlpha(), 1, "PaletteMotion dipped achievement alpha during solid look switch")
Near(sEdit.fill:EffectiveAlpha(), 1, "PaletteMotion dipped edit popup alpha during solid look switch")
Tick()
Near(sAch.fill:EffectiveAlpha(), 1, "PaletteMotion settled achievement below 1.0 on foreverGlass")
Near(sEdit.fill:EffectiveAlpha(), 1, "PaletteMotion settled edit popup below 1.0 on foreverGlass")

-- 3) PaletteMotion burned-in gradient followed by non-gradient solidSurfaces toggle.
Check(NS.Theme.SetAppearance("solidSurfaces", false), "disable solidSurfaces failed")
FlushRegistry()
Tick()
Near(sAch.fill:EffectiveAlpha(), (0.82 + (0.76 - 0.82) * 0.5) * 0.92, "foreverGlass restored glass alpha")
Check(not sQuestLog.fill:IsShown(), "QuestMapFrame fill must hide again in Glass mode")

Check(NS.Theme.ApplyLook("modernUI2010"), "switch back to modernUI2010 failed")
FlushRegistry()
Tick()
Near(sAch.fill:EffectiveAlpha(), 0.82, "modernUI2010 after PaletteMotion has 0.82 alpha")
ownedButton.parent = settings
Check(NS.Theme.SetAppearance("solidSurfaces", true), "re-enable solidSurfaces after PaletteMotion failed")
FlushRegistry()
Tick()
Near(sAch.fill:EffectiveAlpha(), 1, "burned-in PaletteMotion gradient kept non-gradient modernUI2010 translucent")
Check(owned.solidScope == "options", "re-enabling solid fills left a stale button scope")
Near(sSet.fill:EffectiveAlpha(), 1, "settings shell stayed translucent after PaletteMotion + solidSurfaces")
Near(sEdit.fill:EffectiveAlpha(), 1, "edit popup stayed translucent after PaletteMotion + solidSurfaces")

-- 4) Reduced motion off/on while toggling solidSurfaces must never restore stale alpha.
Check(NS.Theme.SetAppearance("reduceMotion", true), "reduceMotion on failed")
FlushRegistry()
Check(NS.Theme.SetAppearance("solidSurfaces", false), "solidSurfaces off under reduceMotion failed")
FlushRegistry()
Near(sAch.fill:EffectiveAlpha(), 0.82, "solidSurfaces off under reduceMotion did not restore translucency")
Check(NS.Theme.SetAppearance("solidSurfaces", true), "solidSurfaces on under reduceMotion failed")
FlushRegistry()
Near(sAch.fill:EffectiveAlpha(), 1, "solidSurfaces on under reduceMotion failed to reach 1.0")
Check(NS.Theme.SetAppearance("reduceMotion", false), "reduceMotion off failed")
FlushRegistry()

-- 5) PublicMenuStyle dropdown popup fill respects solidSurfaces.
local menuScope = { released = false, suspended = false, releaseEpoch = 1,
    client = { released = false, unregisterPending = false } }
local baseMixin = {
    Generate = Noop,
    GetInset = function() return 0, 0, 0, 0 end,
    GetChildExtentPadding = function() return 0, 0 end,
}
local mixin = assert(NS.PublicMenuStyle.CreateMixin(baseMixin, menuScope, function() return true end))
local menuHost = Frame("Frame", UIParent)
menuHost.IsCompositorManaged = function() return true end
NS.Safety.IsCompositorManaged = function(t) return t == menuHost end
mixin.Generate(menuHost)
Near(menuHost.textures[1].solid[4], 1, "PublicMenuStyle popup fill not solid when solidSurfaces=true")
Check(NS.Theme.SetAppearance("solidSurfaces", false), "disable solidSurfaces for menu check")
FlushRegistry()
local menuHost2 = Frame("Frame", UIParent)
NS.Safety.IsCompositorManaged = function(t) return t == menuHost2 end
mixin.Generate(menuHost2)
Near(menuHost2.textures[1].solid[4], 0.94, "PublicMenuStyle popup fill did not restore popup alpha")

-- 6) Per-scope solid background filtering (gear submenu).
Check(NS.Theme.SetAppearance("solidSurfaces", true), "re-enable solidSurfaces for per-scope checks")
Check(NS.Theme.IsAllSolidSurfaces(), "all scopes should be solid by default")
Check(NS.Theme.SetSolidSurfaceScope("windows", false), "disable windows scope failed")
Check(NS.Theme.SetSolidSurfaceScope("popups", false), "disable popups scope failed")
Check(NS.Theme.SetSolidSurfaceScope("addons", false), "disable addons scope failed")
FlushRegistry()
Tick()

Check(not NS.Theme.IsAllSolidSurfaces(), "partial scopes must not report IsAllSolidSurfaces")
Near(sAch.fill:EffectiveAlpha(), 0.82, "windows scope disabled should keep achievement glassy")
Near(sSet.fill:EffectiveAlpha(), 1, "options scope enabled must keep settings solid")
Near(sEdit.fill:EffectiveAlpha(), 1, "options scope enabled must keep edit mode popup solid")
Near(sMap.fill:EffectiveAlpha(), 1, "mapQuests scope enabled must keep world map solid")
Check(sQuestLog.fill:IsShown(), "mapQuests scope enabled must show QuestMapFrame fill")
Near(sQuestLog.fill:EffectiveAlpha(), 1, "mapQuests scope enabled must keep QuestMapFrame solid")
Near(sPopup.fill:EffectiveAlpha(), 0.94, "popups scope disabled should keep StaticPopup translucent")
Near(sSoft.fill:EffectiveAlpha(), 0.82 * 0.65, "addons scope disabled should keep addon skin translucent")

local menuHost3 = Frame("Frame", UIParent)
NS.Safety.IsCompositorManaged = function(t) return t == menuHost3 end
mixin.Generate(menuHost3)
Near(menuHost3.textures[1].solid[4], 0.94, "PublicMenuStyle must follow popups scope when disabled")

Check(NS.Theme.SetSolidSurfaceScope("addons", true), "enable addons scope failed")
Check(NS.Theme.SetSolidSurfaceScope("popups", true), "enable popups scope failed")
FlushRegistry()
Tick()
Near(sSoft.fill:EffectiveAlpha(), 1, "addons scope enabled must make addon skin solid")
Near(sPopup.fill:EffectiveAlpha(), 1, "popups scope enabled must make StaticPopup solid")
Near(sAch.fill:EffectiveAlpha(), 0.82, "windows scope still disabled must stay glassy")

Check(NS.Theme.SetSolidSurfaceScope("all", false), "clear all scopes failed")
FlushRegistry()
Tick()
Near(sSet.fill:EffectiveAlpha(), 0.82, "clear all scopes must make options glassy")
Check(not sQuestLog.fill:IsShown(), "clear all scopes must hide QuestMapFrame fill under Glass")

Check(NS.Theme.SetSolidSurfaceScope("all", true), "select all scopes failed")
FlushRegistry()
Tick()
Check(NS.Theme.IsAllSolidSurfaces(), "select all scopes must restore IsAllSolidSurfaces")
Near(sAch.fill:EffectiveAlpha(), 1, "select all scopes must make achievement solid")
Check(not NS.Theme.SetSolidSurfaceScope("unknown", true), "invalid scope must be rejected")
Check(not NS.Theme.SetSolidSurfaceScope("windows", "yes"), "non-boolean scope value must be rejected")

-- One texture selection follows scope changes, native shape changes and delayed media.
Check(not sAch.pattern and not sMap.pattern, "default skin allocated a pattern")
Check(not NS.Theme.SetAppearance("solidTexture", secret), "secret texture accepted")
Check(not NS.Theme.SetAppearance("solidTexture", "sound:Wood"), "invalid texture type accepted")
Check(NS.Theme.SetAppearance("solidTexture", "background:Wood"), "could not choose a solid texture")
FlushRegistry()
Tick()
for _, state in ipairs({ sAch, sSet, sEdit, sMap, sQuestLog, sPopup, sSoft }) do
    Check(state.pattern and state.pattern.asset == "wood.blp" and state.pattern:IsShown(), "missing scoped texture")
    Near(state.fill:EffectiveAlpha(), 1, "selected texture lost its opaque backing")
    Check(state.pattern.mask.asset == state.geometry.fill, "custom texture ignores window geometry")
    Check(state.pattern.level > state.fill.level and (not state.depth or state.depth.level > state.pattern.level),
        "pattern hidden behind another layer")
end
Check(not owned.pattern, "background texture repainted a button")
-- A second fill runs across both PaperDoll windows, above their shells.
NS.ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end }
NS.AdapterKit = { SurfaceSpec = function(role) return { role = role } end, Ensure = function() return true end }
local clipped = {}
NS.SuiteCore = function() return { Skin = {
    GetRoundedWindowGeometry = function() return {} end,
    MaskOwnedWindow = function(_, _, geometry, fill, pattern)
        if geometry and pattern then clipped[pattern] = fill end
        return { active = geometry ~= nil }
    end,
} } end
Load("Adapters/PaperDollChrome.lua")
local doll = Frame("Frame", UIParent, "InspectFrame")
doll.GetFrameLevel = function() return 1 end
local owner = {}
NS.PaperDollChrome.Window(owner, doll, true)
local band = doll.textures[3]
Check(band and not band:IsShown(), "prepared header exposed or missing texture")
NS.PaperDollChrome.Window(owner, doll)
Check(band:IsShown() and band.asset == "wood.blp" and band.level > doll.textures[1].level,
    "inspect header texture behind its backing")
-- Headers and strips share their materials with interactive tabs and buttons.
local strips = {}
for _, role in ipairs({ "microBar", "microBarForever", "microBarModern", "microBarDark", "navigation" }) do
    local strip = NS.Surface.Attach(Frame("Frame", UIParent), { role = role, backgroundSurface = role == "navigation" })
    Check(strip.pattern and strip.pattern:IsShown() and strip.pattern.asset == "wood.blp", "plain strip: " .. role)
    strips[#strips + 1] = strip
end
for _, role in ipairs({ "shell", "panel", "card", "microBarForever" }) do
    local preview = NS.Surface.Attach(Frame("Button", UIParent), { role = role, ownedArt = true })
    Check(preview.pattern and preview.pattern:IsShown(), "clickable sample lost background: " .. role)
end
local heading = NS.Surface.Attach(Frame("Frame", settings), { role = "navigationActive", backgroundSurface = true })
Check(heading.pattern and heading.pattern:IsShown(), "game menu header ignored texture")
for _, role in ipairs({ "navigation", "navigationActive", "microButton", "button", "input", "status" }) do
    local control = NS.Surface.Attach(Frame("Frame", settings), { role = role })
    Check(not control.pattern, "texture on a control: " .. role)
end
for _, spec in ipairs({ { role = "card", listItem = true }, { role = "panel", fillVisible = false },
    { role = "panel", interactive = true }, { role = "card", activeRole = "navigationActive" } }) do
    Check(not NS.Surface.Attach(Frame("Frame", settings), spec).pattern, "selection or hidden fill got a texture")
end
Check(not NS.Surface.Attach(Frame("Button", settings), { role = "card" }).pattern, "clickable card got texture")
local originalPattern = sAch.pattern
local oldShape = sAch.pattern.mask.asset
local nextShape = sAch.geometry.shape == "square" and "round" or "square"
NS.Surface.Attach(achievement, { role = "shell", shape = nextShape, radius = 8, inset = 2 })
Check(sAch.pattern.mask.asset == sAch.geometry.fill and sAch.pattern.mask.asset ~= oldShape, "mask missed a shape change")
achievement:Hide()
achievement:Show()
for i = 1, 16 do
    Tick(1)
    Near(sAch.pattern:GetAlpha(), sAch.fill:GetAlpha(), "pattern did not follow window motion")
end
local cold = Frame("Frame", UIParent, "ColdShell")
local coldSpec = { role = "shell" }
local staged = NS.Surface.Ensure(cold, coldSpec, true)
Check(staged.pattern and not staged.pattern:IsShown(), "prepared shell exposed texture early")
NS.Surface.Ensure(cold, coldSpec)
Check(staged.pattern:IsShown(), "prepared shell failed to adopt pattern")
Check(NS.Theme.SetSolidSurfaceScope("windows", false), "scope toggle failed")
FlushRegistry()
Check(not sAch.pattern:IsShown() and sSet.pattern:IsShown(), "scope leaked to other windows")
Check(not band:IsShown() and doll.textures[1]:IsShown(), "header ignored windows scope")
Check(not strips[1].pattern:IsShown() and heading.pattern:IsShown(), "strip ignored its own scope")
local container = Frame("Frame", settings)
local moving = NS.Surface.Attach(Frame("Frame", container), { role = "panel" })
Check(moving.pattern and moving.pattern:IsShown(), "missing options texture before reparent")
container.parent = achievement
NS.Surface.Refresh(moving.target)
Check(not moving.pattern:IsShown() and moving.fill:EffectiveAlpha() < 1, "pooled panel retained options scope")
container.parent = settings
NS.Registry.RefreshAll()
Check(moving.pattern:IsShown() and moving.fill:EffectiveAlpha() == 1, "settings pass kept old scope")
Check(NS.Theme.SetSolidSurfaceScope("windows", true), "restore scope failed")
Check(NS.Theme.SetAppearance("solidTexture", "statusbar:Wood"), "statusbar selection failed")
FlushRegistry()
for _, strip in ipairs(strips) do
    Check(strip.pattern:IsShown() and strip.pattern.asset == "linen.tga" and strip.target.maskCount == 1,
        "strip texture stale or mask recreated")
end
Check(band:IsShown() and band.asset == "linen.tga" and #doll.textures == 3, "stale or stacked header texture")
if NS.Geometry.ShapedWindows() then Check(clipped[band] == doll.textures[1], "unclipped header texture") end
NS.PaperDollChrome.Release({ ForgetPasses = Noop, registry = { Release = Noop } }, owner)
Check(not band:IsShown(), "released header retained its texture")
Check(sAch.pattern == originalPattern and sAch.pattern.asset == "linen.tga" and achievement.maskCount == 1, "texture change recreated layers")
NS.Surface.SetVisible(achievement, false)
Check(not sAch.pattern:IsShown(), "texture outlived its window")
NS.Surface.SetVisible(achievement, true)
Check(sAch.pattern:IsShown(), "texture missed reopen")
local texturedMenu = Frame("Frame", UIParent)
NS.Safety.IsCompositorManaged = function(t) return t == texturedMenu end
mixin.Generate(texturedMenu)
Check(texturedMenu.textures[2].asset == "linen.tga" and texturedMenu.textures[1].solid[4] == 1, "menu texture or backing missing")
local localFile = [[Interface\AddOns\My Art\Blue Sea.tga]]
Check(not NS.IsSolidTextureKey([[C:\Desktop\Image.tga]]) and not NS.IsSolidTextureKey("Unqualified"), "invalid path")
Check(NS.Theme.SetAppearance("solidTexture", localFile), "direct window texture rejected")
FlushRegistry()
Check(sAch.pattern == originalPattern and sAch.pattern.asset == localFile, "local texture did not reach the existing surface")
Check(NS.SharedMedia.SolidTexture("statusbar:Wood") == "linen.tga" and NS.SharedMedia.SolidTexture() == localFile,
    "local file and SharedMedia asset shared a stale cache")
Check(NS.Theme.SetAppearance("solidTexture", "background:Late"), "late media key rejected")
FlushRegistry()
Check(not sAch.pattern:IsShown() and sAch.fill:IsShown(), "missing selection must retain solid fill")
media.background.Late = "late.blp"
NS.SharedMedia:OnRegistered(nil, "background", "Late")
FlushRegistry()
Check(sAch.pattern:IsShown() and sAch.pattern.asset == "late.blp", "late texture did not repaint")
Check(NS.Theme.SetAppearance("solidSurfaces", false), "could not return to glass")
FlushRegistry()
Check(not sAch.pattern:IsShown() and NS.DB.theme.solidTexture == "background:Late", "glass lost selection or kept texture")
Check(NS.Theme.SetAppearance("solidSurfaces", true) and NS.Theme.SetAppearance("solidTexture", ""), "reset failed")
FlushRegistry()
Check(not sAch.pattern:IsShown() and sAch.fill:IsShown(), "reset lost the plain fill")
Check(not heading.pattern:IsShown() and not strips[1].pattern:IsShown(), "reset missed header or bar")
Check(not sAch.depth or sAch.depth.level == -6, "plain depth layer changed")

-- 7) Combat lockdown refuses SetSolidSurfaceScope without mutating state.
local inCombat = false
NS.IsCombatLocked = function() return inCombat end
inCombat = true
Check(not NS.Theme.SetAppearance("solidTexture", "background:Wood") and NS.DB.theme.solidTexture == "", "combat texture write")
Check(not NS.Theme.SetSolidSurfaceScope("windows", false), "combat must refuse SetSolidSurfaceScope")
Check(NS.DB.theme.solidSurfaceScopes.windows == true, "combat refusal must preserve scope state")
Check(not NS.Theme.SetSolidSurfaceScope("all", false), "combat must refuse clear all")
Check(NS.Theme.IsAllSolidSurfaces(), "combat refusal must preserve all-solid state")
inCombat = false

-- 8) SkinningEditors gear button & submenu wiring for skin:theme.solidSurfaces.
local openedMenu, tooltipFn
local kitCalls = 0
local P = {
    M = {
        TrackRefresh = Noop,
        AddTooltip = function(widget, title, bodyFn)
            if title == "Solid background areas" then tooltipFn = bodyFn end
        end,
    },
    W = { SetControlEnabled = Noop },
    T = {
        controlHeights = { input = 22 },
        spacing = { sm = 6 },
        colors = { text = { 1, 1, 1 }, accent = { 0.2, 0.6, 1 }, muted = { 0.6, 0.6, 0.6 } },
    },
    Tr = function(s) return s end,
    HM = { SkipHistoryCheckpoint = Noop, ExcludeFromSearch = Noop },
    Suite = { PixelLayoutRegion = function(r) return r end },
    Combat = function() return inCombat end,
    AnchoredContextMenu = function(anchor, builder)
        local entries = {}
        local menu = {
            CreateTitle = function(_, label) entries[#entries + 1] = { kind = "title", label = label } end,
            CreateCheckbox = function(_, label, get, set)
                entries[#entries + 1] = { kind = "check", label = label, get = get, set = set }
            end,
            CreateDivider = function() entries[#entries + 1] = { kind = "divider" } end,
            CreateButton = function(_, label, onClick)
                entries[#entries + 1] = { kind = "button", label = label, onClick = onClick }
            end,
        }
        builder(anchor, menu)
        openedMenu = entries
    end,
    SkinPageKit = {
        Change = function(_, _, _, fn)
            kitCalls = kitCalls + 1
            return fn()
        end,
    },
    SkinningStore = {
        Loaded = function() return NS end,
        Row = function(key)
            if key == "skin:theme.solidSurfaces" then
                return { kind = "checkbox", label = "Solid backgrounds", get = function() return NS.DB.theme.solidSurfaces end,
                    set = function(v) NS.Theme.SetAppearance("solidSurfaces", v) end }
            end
        end,
        Placed = function(data) return data end,
    },
}
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Appearance/SkinningEditors.lua"))("MSUF_Suite_Options", P)
P.SkinningEditors.ActionRows = {}

local rowFrame = Frame("Frame", UIParent)
local row = { frame = rowFrame, widgets = {}, refreshers = {} }
local mod = {
    rows = {
        PlainRows = function(_, r)
            r.widgets[#r.widgets + 1] = Frame("CheckButton", r.frame)
            return -28
        end,
    },
}
local env = { ctx = {}, sectionId = "opacity", controlWidth = 240, ui = {}, part = { key = "opacity", row = {} } }
P.SkinningEditors.SkinRow(mod, env, row, { keys = { "skin:theme.solidSurfaces" } })

Check(row.solidScopesGear ~= nil, "solidSurfaces row must attach solidScopesGear button")
Check(row.solidScopesGear.textures[1].desaturated, "scope gear must use a neutral icon before tinting")
Check(type(tooltipFn) == "function", "solidScopesGear must register dynamic tooltip")
Check(tooltipFn() == "Choose which areas use solid backgrounds.", "all-selected tooltip should omit subset count")

row.solidScopesGear:Fire("OnClick")
Check(type(openedMenu) == "table", "clicking gear must open AnchoredContextMenu")
local checksByLabel, buttonsByLabel = {}, {}
for _, item in ipairs(openedMenu) do
    if item.kind == "check" then checksByLabel[item.label] = item end
    if item.kind == "button" then buttonsByLabel[item.label] = item end
end
Check(checksByLabel["Blizzard windows"] and checksByLabel["Options and Edit Mode"]
    and checksByLabel["World Map and Quests"] and checksByLabel["Popups and menus"]
    and checksByLabel["Addon skins"], "submenu must expose all 5 solid scopes")
Check(buttonsByLabel["Select all"] and buttonsByLabel["Clear all"], "submenu must expose Select all and Clear all")

-- Toggle Blizzard windows OFF through the submenu checkbox.
Check(checksByLabel["Blizzard windows"].get() == true, "Blizzard windows checkbox starts checked")
checksByLabel["Blizzard windows"].set()
FlushRegistry()
Tick()
Check(checksByLabel["Blizzard windows"].get() == false, "Blizzard windows checkbox toggled off")
Check(kitCalls == 1, "submenu checkbox must route through SkinPageKit.Change")
Check(tooltipFn():find("4 of 5 areas selected.", 1, true) ~= nil, "partial tooltip must report 4 of 5 areas selected")
Near(sAch.fill:EffectiveAlpha(), 0.82, "submenu toggle off must restore glass alpha on achievement")
Near(sSet.fill:EffectiveAlpha(), 1, "submenu toggle off must keep options solid")

-- Clear all and Select all via submenu buttons.
buttonsByLabel["Clear all"].onClick()
FlushRegistry()
Tick()
Check(tooltipFn():find("0 of 5 areas selected.", 1, true) ~= nil, "clear all tooltip must report 0 of 5 areas selected")
Near(sSet.fill:EffectiveAlpha(), 0.82, "clear all button must restore glass alpha on options")

buttonsByLabel["Select all"].onClick()
FlushRegistry()
Tick()
Check(tooltipFn() == "Choose which areas use solid backgrounds.", "select all must clear subset count from tooltip")
Check(NS.Theme.IsAllSolidSurfaces(), "select all button must restore IsAllSolidSurfaces")

print("Suite skin solid surfaces: " .. checks .. " checks passed")
