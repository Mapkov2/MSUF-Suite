-- Real cosmetic layers: pooled Game Menu buttons must paint on combat opens.
-- The deterministic fixture cannot establish native rendering or taint safety.
local root = assert(arg[1], "Suite root required")
local file = assert(io.open(root .. "/tools/tests/suite_skin_motion_contract.lua", "rb"))
local source = file:read("*a")
file:close()
local stop = assert(source:find("\nlocal parent = Target(\"Frame\", UIParent)", 1, true), "motion fixture boundary moved")
local fixture = assert(loadstring(source:sub(1, stop - 1) .. "\n" .. [[
return { NS = NS, Target = Target, Texture = Texture, Load = Load, Tick = Tick,
    created = created, clock = clock, SetLockdown = function(value) lockdown = value end,
    ForeignWrites = function() return foreignWrites end,
    NativeCounts = function() return textures, frames end }
]], "@suite_skin_game_menu_combat_fixture"))()
local NS, Target, Texture = fixture.NS, fixture.Target, fixture.Texture
local checks, writes, enumerations, childReads = 0, 0, 0, 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

-- Actual hook dispatch, with the native implementation running first.
hooksecurefunc = function(target, name, callback)
    local previous = assert(target[name])
    target[name] = function(...)
        local result = previous(...)
        callback(...)
        return result
    end
end
local pending = {}
C_Timer = {
    After = function(delay, callback)
        Check(delay == 0, "skin introduced a repeating or delayed background timer")
        pending[#pending + 1] = callback
    end,
    NewTicker = function() error("skin introduced a repeating ticker") end,
}
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
local function Flush()
    local rounds = 0
    while #pending > 0 do
        rounds = rounds + 1
        Check(rounds <= 4, "skin queued itself repeatedly without new input")
        local current = pending
        pending = {}
        for _, callback in ipairs(current) do callback() end
    end
end
fixture.Load("../MSUF_Suite/Appearance/CombatGate.lua")
fixture.Load("../MSUF_Suite/Appearance/Cosmetics.lua")
fixture.Load("Adapters/AdapterKit.lua")
fixture.Load("Adapters/AdapterTextColors.lua")
fixture.Load("Adapters/GameMenu.lua")
NS.IsCombatLocked = function() return InCombatLockdown() or NS.Motion.combat end
debugprofilestop = function() return 0 end
UnitClass = function() return "Rogue", "ROGUE" end
C_ClassColor = { GetClassColor = function() return { r = 1, g = 0.96, b = 0.41, a = 1 } end }

local function Combat(value)
    if not value then fixture.SetLockdown(false) end
    for _, frame in ipairs(fixture.created) do
        local event = value and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED"
        if frame.events[event] then frame:Fire("OnEvent", event) end
    end
    fixture.SetLockdown(value)
end

local function NewTexture()
    local texture = Texture()
    for _, name in ipairs({ "SetAlpha", "SetTexture", "SetGradient", "SetVertexColor", "SetPoint",
        "SetSize", "SetRotation", "Show", "Hide" }) do
        local callback = texture[name]
        texture[name] = function(...)
            writes = writes + 1
            return callback(...)
        end
    end
    return texture
end
local function NewTarget(kind, parent)
    local target = Target(kind, parent)
    target.children = {}
    function target:GetChildren()
        childReads = childReads + 1
        return unpack(self.children)
    end
    function target:CreateTexture()
        Check(not self.forbidden and (not NS.IsCombatLocked() or not self.protected),
            "created artwork on a forbidden or protected combat target")
        return NewTexture()
    end
    if parent then parent.children[#parent.children + 1] = target end
    return target
end
local function Button(parent, slices)
    local button = NewTarget("Button", parent)
    if slices ~= false then
        button.Left, button.Center, button.Right = NewTexture(), NewTexture(), NewTexture()
    end
    button.nativeClick = function() end
    button:SetScript("OnClick", button.nativeClick)
    return button
end
local function NativeReset(button)
    button.nativeHighlight, button.nativePushed, button.nativeDisabled = NewTexture(), NewTexture(), NewTexture()
    button:SetHighlightTexture(button.nativeHighlight)
    button:SetPushedTexture(button.nativePushed)
    button:SetDisabledTexture(button.nativeDisabled)
    if button.Left then
        button.Left:SetAlpha(1)
        button.Center:SetAlpha(1)
        button.Right:SetAlpha(1)
    end
end
local function Skinned(button, inset)
    local state = NS.Registry.GetSurface(button)
    return state and state.kind == "button" and state.spec.inset == inset
        and button:GetHighlightTexture() == state.highlight
        and button:GetPushedTexture() == state.pushed
        and button:GetDisabledTexture() == state.disabled
        and (not button.Left or button.Left:GetAlpha() == 0 and button.Center:GetAlpha() == 0 and button.Right:GetAlpha() == 0)
        and button:GetScript("OnClick") == button.nativeClick
end

local menu = NewTarget("Frame")
menu.Header = NewTarget("Frame", menu)
menu.Border = { Bg = NewTexture() }
menu.shown = false
local pool = { active = {} }
function pool:EnumerateActive()
    enumerations = enumerations + 1
    return next, self.active, nil
end
function pool:IsActive(button) return self.active[button] == true end
function pool:Acquire() error("skin acquired a native pooled button") end
function pool:Release() error("skin released a native pooled button") end
menu.buttonPool = pool
function menu:InitButtons()
    for button in pairs(self.buttonPool.active) do NativeReset(button) end
end
-- Blizzard_SharedXML/Mainline/Frame/MainMenuFrameTemplates.xml:
-- the same white font for normal and hover, a separate disabled font.
do
    local native, disabled = { path = "Blizzard.ttf" }, {}
    function native:GetFont() return self.path, 16, "" end
    function native:SetFont(path) self.path = path return true end
    GameFontHighlightLarge = native
    function CreateFont()
        return {
            CopyFontObject = function(self, base) self.base, self.path = base, base and base.path end,
            SetTextColor = function(self, ...) self.color = {...} end,
        }
    end
    local sample = Button(menu)
    NativeReset(sample)
    sample.normal, sample.highlightFont, sample.disabledFont = native, native, disabled
    function sample:GetNormalFontObject() return self.normal end
    function sample:GetHighlightFontObject() return self.highlightFont end
    function sample:SetNormalFontObject(font)
        self.normal, self.visibleColor, self.visiblePath = font, font.color and font.color[1], font.path
    end
    function sample:SetHighlightFontObject(font) self.highlightFont = font end
    local function Direct(slices, normal, hover)
        local button = Button(menu, slices)
        NativeReset(button)
        button.normal, button.highlightFont, button.disabledFont = normal, hover, disabled
        button.GetNormalFontObject, button.GetHighlightFontObject = sample.GetNormalFontObject, sample.GetHighlightFontObject
        button.SetNormalFontObject, button.SetHighlightFontObject = sample.SetNormalFontObject, sample.SetHighlightFontObject
        return button
    end
    local launcher, other = Direct(true, native, native), Direct(true, native, native)
    MSUF_GameMenuButton = launcher
    pool.active[sample] = true
    Check(NS.GameMenuSkin.Apply(menu, "sample-menu"), "game menu failed")
    Check(sample.normal ~= native and sample.normal.base == native and sample.highlightFont == sample.normal
        and sample.disabledFont == disabled, "Esc buttons do not follow Primary text in both enabled states")
    Check(launcher.normal == sample.normal and launcher.highlightFont == sample.normal and other.normal == native,
        "Open MSUF is outside the native pool and lost its primary font")
    local r, g, b = NS.Theme.GetColor("text")
    Check(sample.normal.color[1] == r and sample.normal.color[2] == g and sample.normal.color[3] == b, "wrong button color")
    local get = NS.Theme.GetColor
    NS.Theme.GetColor = function(key)
        if key == "text" then return .39, .76, .25, 1 end
        return get(key)
    end
    NS.Registry.NotifyListeners("color", "text")
    Flush()
    Check(sample.visibleColor == .39, "open Esc buttons kept a snapshot of the previous font color")
    Check(launcher.visibleColor == .39 and launcher.disabledFont == disabled, "Open MSUF did not follow live edits")
    local marked = {}
    NS.GameMenuSkin.VisitLabels(function(f) marked[f] = true end)
    Check(marked[launcher] and not marked[other], "hover missed the launcher or captured a foreign button")
    NS.Theme.GetColor = get
    NS.Registry.NotifyListeners("color", "text")
    Flush()
    local external = {}
    sample.highlightFont = external
    -- The host changes its font without a Skinning setting (FontBridge.lua).
    do
        local hostPath, enabled, windows = "First.ttf", NS.DB.enabled, NS.DB.blizzardWindowsEnabled
        NS.DB.enabled, NS.DB.blizzardWindowsEnabled = true, true
        NS.DB.typography = { enabled = true, followMSUF = true, applyChat = false }
        NS.BlizzardFontNames, GetFonts = { "GameFontHighlightLarge" }, function() return { "GameFontHighlightLarge" } end
        EventUtil = { ContinueOnAddOnLoaded = function() end, ContinueAfterAllEvents = function() end }
        NS.SuiteCore = function() return { HostBridge = { HostFontPath = function() return hostPath end } } end
        NS.CharacterDetails, NS.CharacterStats = { RefreshFonts = function() end }, { RefreshFonts = function() end }
        local client = NS.Client
        NS.Client = setmetatable({ IsAddOnLoaded = function() return true end }, { __index = client })
        fixture.Load("Core/Typography.lua")
        NS.Typography.ApplyConfigured()
        Flush()
        hostPath = "Second.ttf"
        NS.Typography.ApplyConfigured()
        Flush()
        Check(native.path == "Second.ttf" and sample.visiblePath == "Second.ttf" and launcher.visiblePath == "Second.ttf",
            "Esc buttons kept the previous font after the host changed it")
        Check(sample.highlightFont == external and other.normal == native, "the font change took a foreign button font")
        NS.Typography.Restore()
        NS.DB.enabled, NS.DB.blizzardWindowsEnabled, NS.DB.typography, NS.Client = enabled, windows, nil, client
    end
    NS.GameMenuSkin.Disable(menu, "sample-menu")
    Check(sample.normal == native and sample.highlightFont == external, "button restore replaced a foreign font")
    Check(launcher.normal == native and launcher.highlightFont == native, "launcher restore failed")
    table.remove(menu.children)
    table.remove(menu.children)
    local normal, hover = {}, {}
    GameFontNormal, GameFontHighlight = normal, hover
    local fallback = Direct(false, normal, hover)
    MSUF_GameMenuButton = fallback
    Check(NS.GameMenuSkin.Apply(menu, "sample-menu") and Skinned(fallback, 0), "named panel template launcher missed skin")
    Check(fallback.normal ~= normal and fallback.highlightFont ~= hover and fallback.normal.color[1] == r,
        "UIPanelButtonTemplate launcher did not inherit primary text")
    NS.GameMenuSkin.Disable(menu, "sample-menu")
    Check(fallback.normal == normal and fallback.highlightFont == hover, "launcher lost original panel-template fonts")
    table.remove(menu.children)
    MSUF_GameMenuButton, GameFontNormal, GameFontHighlight = nil, nil, nil
    pool.active[sample] = nil
    table.remove(menu.children)
    GameFontHighlightLarge, CreateFont = nil, nil
end
Check(NS.GameMenuSkin.Apply(menu, "combat-menu"), "initial hidden Game Menu skin setup failed")
Flush()
local ownerGroups = {}
for _, action in ipairs({ "apply", "enable" }) do
    local group = { owner = "combat-owner-" .. action, action = action, first = Button(nil), second = Button(nil) }
    NativeReset(group.first)
    NativeReset(group.second)
    Check(NS.ControlSkin.ApplyButton(group.first, group.owner) ~= nil
        and NS.ControlSkin.ApplyButton(group.second, group.owner) ~= nil, "owner-release setup failed")
    ownerGroups[#ownerGroups + 1] = group
end

-- No button existed at setup. Blizzard acquires it only on the combat open.
Combat(true)
menu.shown = true
local first = Button(menu)
pool.active[first] = true
menu:InitButtons()
Check(Skinned(first, 0), "first combat-created pooled button kept native art")
Check(NS.CombatGate.GetPendingCount() == 0, "safe first-open art was deferred until combat ended")
Check(NS.Registry.GetSurface(first).motion ~= nil and NS.Motion.count == 0,
    "first combat paint missed motion binding or installed an idle driver")
first:Fire("OnEnter")
Check(NS.Motion.count > 0, "first combat-open button could not animate hover")
fixture.Tick(4)
first:Fire("OnLeave")
fixture.Tick(30)
Check(NS.Motion.count == 0 and fixture.clock:GetScript("OnUpdate") == nil,
    "combat hover did not finish and remove its animation driver")

-- Rebuilding pooled buttons must repair their native state textures immediately.
local originalSurface = NS.Registry.GetSurface(first)
menu:InitButtons()
Check(Skinned(first, 0) and NS.Registry.GetSurface(first) == originalSurface,
    "combat pool rebuild failed to restore existing cosmetic state")
do
    local redraws, full = 0, NS.Surface.SkinOwnedButton
    NS.Surface.SkinOwnedButton = function(button, ...)
        if button == first then redraws = redraws + 1 end
        return full(button, ...)
    end
    for _ = 1, 12 do menu:InitButtons() end
    NS.Surface.SkinOwnedButton = full
    Check(redraws == 0 and Skinned(first, 0), "warm pool rebuild repainted or missed native slot repair")
end
Check(#pending == 1, "combat pool rebuilds did not coalesce the late direct-button pass")
local late = Button(menu)
local msuf = Button(menu, false)
menu.MSUF = msuf
NativeReset(late)
NativeReset(msuf)
local reads = enumerations
Flush()
Check(Skinned(late, 0) and Skinned(msuf, 0), "late addon/MSUF buttons missed the combat skin")
Check(reads == enumerations, "late direct-button pass revisited the native pool")
Check(NS.Motion.count == 0 and NS.CombatGate.GetPendingCount() == 0, "combat skin left animation/deferred work")

-- The other MSUF template keeps its no-inset bounds too.
local msufThree = Button(menu)
menu.MSUF = msufThree
menu:InitButtons()
Check(Skinned(msufThree, 0), "MSUF three-slice combat button lost its full-width border")
Flush()

-- Generic panel hooks may run before or after the game-menu adapter. Compare
-- real fill, edge and interaction anchors, not just stored skin specifications.
-- Equal 200x36 frames at scale 1.5 must paint equal 300x54 button bounds.
local function CheckButtonBounds(button)
    local surface = assert(NS.Registry.GetSurface(button))
    for _, key in ipairs({ "fill", "edge", "highlight", "pushed", "disabled" }) do
        local points = assert(surface[key]).points
        local left = points.TOPLEFT or points.BOTTOMLEFT
        local right = points.BOTTOMRIGHT or points.TOPRIGHT
        Check(left and right and left.relative == button and right.relative == button
            and left.x == 0 and left.y == 0 and right.x == 0 and right.y == 0,
            key .. " does not use the full shared menu-button bounds")
        Check((button.width + right.x - left.x) * button.scale == 300
            and button.height * button.scale == 54,
            key .. " differs from the neighboring visible button size")
    end
end
local priorAnimations = NS.DB.theme.menuAnimations
for _, animations in ipairs({ true, false }) do
NS.DB.theme.menuAnimations = animations
for _, genericFirst in ipairs({ true, false }) do
for _, slices in ipairs({ true, false }) do
    local custom = Button(menu, slices)
    local genericSkin = slices and NS.ControlSkin.ApplyThreeSliceButton or NS.ControlSkin.ApplyButton
    local pooled = Button(menu)
    custom.width, custom.height, custom.scale = 200, 36, 1.5
    pooled.width, pooled.height, pooled.scale = 200, 36, 1.5
    NativeReset(custom)
    NativeReset(pooled)
    pool.active[pooled], menu.MSUF = true, custom
    -- Native creation can show a generic panel skin before the menu pass.
    if genericFirst then
        Check(genericSkin(custom, "generic-panel") ~= nil, "generic custom skin failed")
        Check(NS.ControlSkin.ApplyThreeSliceButton(pooled, "generic-panel") ~= nil, "generic pooled skin failed")
    end
    menu:InitButtons()
    Flush()
    Check(Skinned(custom, 0) and Skinned(pooled, 0)
        and NS.ControlSkin.GetOwner(custom) == "combat-menu"
        and NS.ControlSkin.GetOwner(pooled) == "combat-menu", "dedicated menu skin did not take ownership")
    CheckButtonBounds(custom)
    CheckButtonBounds(pooled)
    -- A later native show hook must agree with the dedicated menu geometry.
    Check(genericSkin(custom, "generic-panel") ~= nil, "generic custom skin failed")
    Check(NS.ControlSkin.ApplyThreeSliceButton(pooled, "generic-panel") ~= nil, "generic pooled skin failed")
    CheckButtonBounds(custom)
    CheckButtonBounds(pooled)
    local surface = NS.Registry.GetSurface(custom)
    menu:InitButtons()
    Flush()
    Check(Skinned(custom, 0) and Skinned(pooled, 0)
        and NS.ControlSkin.GetOwner(custom) == "combat-menu"
        and NS.ControlSkin.GetOwner(pooled) == "combat-menu", "dedicated menu skin did not take ownership")
    Check(NS.Registry.GetSurface(custom) == surface, "menu reopen recreated its surface")
    CheckButtonBounds(custom)
    CheckButtonBounds(pooled)
end
end
end
NS.DB.theme.menuAnimations = priorAnimations

-- The same real shared layers apply a previously unseen safe surface in combat.
local freshMenu = NewTarget("Frame")
freshMenu.Header = NewTarget("Frame", freshMenu)
freshMenu.buttonPool = { active = {}, EnumerateActive = pool.EnumerateActive, IsActive = pool.IsActive }
freshMenu.InitButtons = function() end
Check(NS.GameMenuSkin.Apply(freshMenu, "fresh-combat-menu"), "first-ever Game Menu apply failed in combat")
Check(NS.Registry.GetSurface(freshMenu) ~= nil, "first-ever combat menu has no shell")

-- Shared public cosmetic paths also work for unprotected targets in combat.
local direct = NewTarget("Button")
Check(NS.Surface.Attach(direct, { role = "panel" }) ~= nil, "safe shared surface attach was deferred")
Check(NS.Surface.SetActive(direct, true), "safe shared selection change was deferred")
Check(NS.Surface.SetVisible(direct, false), "safe shared visibility change was deferred")
Check(NS.Surface.SetVisible(direct, true) and NS.Surface.Refresh(direct), "safe shared refresh was blocked")
Check(NS.Surface.Ensure(direct, NS.Registry.GetSurface(direct).spec) == NS.Registry.GetSurface(direct),
    "safe shared ensure rejected an existing combat surface")
local control = Button(nil)
NativeReset(control)
Check(NS.ControlSkin.ApplyButton(control, "combat-control") ~= nil, "safe shared control apply was deferred")
Check(NS.ControlSkin.Refresh(control), "safe shared control refresh was deferred")
Check(NS.ControlSkin.Disable(control) and control:GetHighlightTexture() == control.nativeHighlight,
    "safe shared control disable failed to restore native state")
Check(NS.ControlSkin.Enable(control) and Skinned(control), "safe shared control enable was deferred")
local search = NewTarget("EditBox")
search.Left, search.Middle, search.Right = NewTexture(), NewTexture(), NewTexture()
Check(NS.ControlSkin.ApplySearchBox(search, "combat-search") ~= nil and search.Left:GetAlpha() == 0,
    "safe shared search-box apply was deferred")

for _, mode in ipairs({ "protected", "explicit", "forbidden" }) do
    local unsafe = Button(menu)
    unsafe.protected = mode ~= "forbidden"
    unsafe.explicit = mode == "explicit"
    unsafe.forbidden = mode == "forbidden"
    Check(NS.Surface.Attach(unsafe, { allowImplicitProtected = true }) == nil,
        mode .. " target accepted shared surface art")
    Check(NS.Surface.SkinOwnedButton(unsafe, { allowImplicitProtected = true }) == nil,
        mode .. " target accepted shared button art")
    Check(NS.ControlSkin.ApplyButton(unsafe, "unsafe", { allowImplicitProtected = true }) == nil,
        mode .. " target accepted control skin")
    Check(NS.ControlSkin.states[unsafe] == nil, mode .. " target created control ownership before rejection")
    pool.active[unsafe] = true
    menu:InitButtons()
    Check(NS.Registry.GetSurface(unsafe) == nil, mode .. " Game Menu child accepted cosmetic art")
    pool.active[unsafe] = nil
end
Flush()

-- Configure outside combat, then create a fresh native button during combat.
-- Every shipped palette and appearance look follows the same cold path.
-- NS.PresetOverrides is lazy; iterate NS.PaletteOrder plus "custom" so every
-- shipped palette stays covered.
local variants, paletteCount = {}, 0
local paletteNames = { "custom" }
for _, name in ipairs(NS.PaletteOrder) do paletteNames[#paletteNames + 1] = name end
for _, name in ipairs(paletteNames) do
    Check(NS.PresetOverrides[name] ~= nil, "missing PresetOverrides entry for palette " .. name)
    variants[#variants + 1] = { kind = "palette", name = name }
    paletteCount = paletteCount + 1
end
Check(paletteCount == #NS.PaletteOrder + 1, "expected full palette coverage")
for name in pairs(NS.LookPresets) do
    if NS.Theme.ValidateLook(name) then variants[#variants + 1] = { kind = "look", name = name } end
end
table.sort(variants, function(a, b) return a.kind .. a.name < b.kind .. b.name end)
for _, variant in ipairs(variants) do
    Combat(false)
    local setter = variant.kind == "look" and NS.Theme.ApplyLook or NS.Theme.ApplyPreset
    Check(setter(variant.name), "could not configure " .. variant.kind .. " " .. variant.name)
    Flush()
    fixture.Tick(30)
    Combat(true)
    local themed = Button(menu)
    pool.active[themed] = true
    menu:InitButtons()
    Check(Skinned(themed, 0), "combat pooled button missed " .. variant.kind .. " " .. variant.name)
    Check(NS.Registry.GetSurface(themed).motion ~= nil and NS.Motion.count == 0,
        "combat skin missed motion binding or started idle work for " .. variant.kind .. " " .. variant.name)
    themed:Fire("OnEnter")
    Check(not NS.Motion.Enabled() or NS.Motion.count > 0,
        "configured combat hover did not animate for " .. variant.kind .. " " .. variant.name)
    themed:Fire("OnLeave")
    fixture.Tick(30)
    Check(NS.Motion.count == 0 and fixture.clock:GetScript("OnUpdate") == nil,
        "combat hover retained a driver for " .. variant.kind .. " " .. variant.name)
    Flush()
    pool.active[themed] = nil
end

-- Protection can change after a prior safe paint. The fast paths re-check it.
NS.Surface.Ensure(direct, NS.Registry.GetSurface(direct).spec)
direct.protected = true
local savedWrites = writes
Check(NS.Surface.Ensure(direct, NS.Registry.GetSurface(direct).spec) == nil,
    "already painted target bypassed its new combat protection")
Check(not NS.Surface.Refresh(direct), "newly protected target accepted an explicit refresh")
Check(not NS.Surface.SetActive(direct, false) and not NS.Surface.SetVisible(direct, false),
    "newly protected target accepted a combat state write")
Check(writes == savedWrites, "newly protected surface was repainted")
Check(NS.CombatGate.GetPendingCount() == 2, "protected state changes did not retain one deferred job each")
direct.protected = false
local superseded = NewTarget("Button")
Check(NS.Surface.Attach(superseded, { role = "panel" }) ~= nil, "supersession surface did not attach")
superseded.protected = true
Check(not NS.Surface.SetActive(superseded, false) and not NS.Surface.SetVisible(superseded, false),
    "supersession setup did not defer protected writes")
superseded.protected = false
Check(NS.Surface.SetActive(superseded, true) and NS.Surface.SetVisible(superseded, true),
    "new safe state request did not run during combat")
Check(NS.CombatGate.GetPendingCount() == 2, "new safe state request retained a stale protected request")
local reattached = NewTarget("Frame")
Check(NS.Surface.Attach(reattached, { role = "panel" }) ~= nil, "reattach setup failed")
reattached.protected = true
Check(not NS.Surface.SetVisible(reattached, false), "reattach setup did not defer visibility")
reattached.protected = false
Check(NS.Surface.Attach(reattached, { role = "panel" }) ~= nil, "safe reattach failed")
Check(NS.CombatGate.GetPendingCount() == 2, "safe reattach retained a stale protected visibility request")
local reskinned = NewTarget("Button")
Check(NS.Surface.SkinOwnedButton(reskinned, { role = "button" }, true) ~= nil, "button reskin setup failed")
reskinned.protected = true
Check(not NS.Surface.SetActive(reskinned, false) and not NS.Surface.SetVisible(reskinned, false),
    "button reskin setup did not defer state")
reskinned.protected = false
Check(NS.Surface.SkinOwnedButton(reskinned, { role = "button" }, true) ~= nil, "safe button reskin failed")
Check(NS.CombatGate.GetPendingCount() == 2, "safe button reskin retained a stale protected state request")
local unspecified = NewTarget("Button")
Check(NS.Surface.SkinOwnedButton(unspecified, { role = "button" }, false) ~= nil, "unspecified-active setup failed")
unspecified.protected = true
Check(not NS.Surface.SetActive(unspecified, true), "unspecified-active setup failed to queue")
unspecified.protected = false
Check(NS.Surface.SkinOwnedButton(unspecified, { role = "button" }) ~= nil,
    "button reskin without an active argument failed")
Check(NS.CombatGate.GetPendingCount() == 3, "unspecified active argument discarded a pending selection")
for _, group in ipairs(ownerGroups) do
    Check(not NS.ControlSkin.DisableOwner(group.owner), "owner release did not defer in combat")
    local applied
    if group.action == "apply" then applied = NS.ControlSkin.ApplyButton(group.first, group.owner)
    else applied = NS.ControlSkin.Enable(group.first) end
    Check(applied, "new individual " .. group.action .. " request did not run during combat")
end

menu:InitButtons()
fixture.Tick(30)
first:Fire("OnEnter")
fixture.Tick(4)
Check(NS.Motion.count > 0, "closed-menu fixture did not start an active hover")
menu.shown = false
-- Native OnHide also reaches a child when its ancestor hides.
menu:Fire("OnHide")
first:Fire("OnHide")
Check(NS.Motion.count == 0 and fixture.clock:GetScript("OnUpdate") == nil,
    "hiding the combat menu did not cancel its active hover immediately")
savedWrites, reads = writes, childReads
Flush()
Check(writes == savedWrites and reads == childReads, "hidden menu's queued callback performed skin work")
reads = enumerations
menu:InitButtons()
Check(reads == enumerations and #pending == 0, "hidden native rebuild started a skin pass")
savedWrites = writes
fixture.Tick(600)
Check(writes == savedWrites and NS.Motion.count == 0 and fixture.clock:GetScript("OnUpdate") == nil,
    "closed combat menu retained frame-by-frame cosmetic work")
menu.shown = true
menu:InitButtons()
menu.forbidden = true
savedWrites, reads = writes, childReads
Flush()
Check(writes == savedWrites and reads == childReads, "forbidden menu's queued callback read its children")
menu.forbidden = false

Combat(false)
Check(NS.CombatGate.GetPendingCount() == 0 and NS.Registry.GetSurface(direct).active == false
    and NS.Registry.GetSurface(direct).visible == false, "protected state requests failed to replay after combat")
Check(NS.Registry.GetSurface(superseded).active == true and NS.Registry.GetSurface(superseded).visible == true,
    "old protected request overwrote the newer safe state at combat end")
Check(NS.Registry.GetSurface(reattached).visible == true and NS.Registry.GetSurface(reskinned).visible == true
    and NS.Registry.GetSurface(reskinned).active == true, "old protected state overwrote a later safe attach or reskin")
Check(NS.Registry.GetSurface(unspecified).active == true, "reskin without active argument lost pending selection")
for _, group in ipairs(ownerGroups) do
    Check(NS.ControlSkin.IsApplied(group.first), "old owner release overrode a newer individual " .. group.action)
    Check(not NS.ControlSkin.IsApplied(group.second), "new individual request canceled another control's owner release")
    Check(NS.ControlSkin.DisableOwner(group.owner) and not NS.ControlSkin.IsApplied(group.first),
        "retained individual control lost its owner cleanup registration")
end
menu.shown = true
menu:InitButtons()
Flush()
Check(Skinned(first, 0) and NS.Registry.GetSurface(first).motion ~= nil,
    "out-of-combat reopen failed to restore normal motion binding")
first:Fire("OnEnter")
Check(NS.Motion.count > 0, "post-combat button hover did not animate")
first:Fire("OnLeave")
fixture.Tick(30)
Check(NS.Motion.count == 0 and fixture.clock:GetScript("OnUpdate") == nil,
    "post-combat hover retained an idle animation driver")
-- Leave the menu open. Changing Shapes must reach the same shell and pooled buttons without another InitButtons.
do
    local suite = { AppearancePrimitives = { CombatGate = NS.CombatGate } }
    assert(loadfile(root .. "/MSUF_Suite/Integrations/MapkoSkin.lua"))("MSUF_Suite", suite)
    MapkoSkin = { addonName = "MSUF_Suite_Skin", DB = NS.DB, Geometry = NS.Geometry, Registry = NS.Registry }
    local shell, button = NS.Registry.GetSurface(menu), NS.Registry.GetSurface(first)
    -- Menu2 registers its art once. Retained surfaces must update even without a new SkinButton call.
    local host = assert(NS.PublicAPI.API:RegisterAddon("MidnightSimpleUnitFrames"))
    local options = NewTarget("Frame")
    local visible, hidden = Button(options, false), Button(options, false)
    MSUFSuite = { HostBridge = { IsOptionsSurface = function(frame) return frame == options end } }
    Check(host:SkinFrame(options, { role = "shell" }) and host:SkinButton(visible, { ownedArt = true })
        and host:SkinButton(hidden, { ownedArt = true }), "Menu2 skin registration failed")
    local popup = NS.Surface.Attach(NewTarget("Frame"), { role = "popup" })
    local plain = NS.Surface.Attach(NewTarget("Frame"), { role = "panel" })
    local panelPaints, shellPaints, refresh = 0, 0, shell.refresh
    plain.refresh = function() panelPaints = panelPaints + 1 end
    shell.refresh = function(state) shellPaints = shellPaints + 1 return refresh(state) end
    local sleeping = NS.Registry.GetSurface(hidden)
    local before = sleeping.geometry
    hidden:Hide()
    local originalReads = enumerations
    local seen = {}
    for step, radius in ipairs({ 6, 8, 16, 20, 24 }) do
        suite.Skin.ApplySuiteShapes("rounded", "rounded", step, 1, true, true, step)
        Flush()
        Check(shell.geometry.radius == radius, "open Game Menu kept the old corner at step " .. step)
        Check(NS.Registry.GetSurface(options).geometry.radius == radius and popup.geometry.radius == radius,
            "open Menu2 window or popup missed step " .. step)
        local art = NS.Registry.GetSurface(visible)
        Check(art.geometry == art.btnPaintGeo and art.geometry == NS.Geometry.Resolve(art.spec),
            "visible Menu2 control retained stale art")
        Check(sleeping.geometry == before and sleeping.stale, "a hidden options button was painted during the drag")
        Check(not seen[button.geometry.fill] and button.geometry == button.btnPaintGeo,
            "open Game Menu kept old button or hover geometry at step " .. step)
        seen[button.geometry.fill] = true
    end
    Check(button.geometry.shape == "pill", "Strong lost the original pill")
    hidden:Show()
    Check(not sleeping.stale and sleeping.geometry.shape == "pill", "hidden Menu2 button missed the final step on show")
    savedWrites = writes
    suite.Skin.ApplySuiteShapes("rounded", "rounded", 5, 1, true, true, 5)
    Check(#pending == 0 and writes == savedWrites and enumerations == originalReads, "same strength repainted or re-read the pool")
    shellPaints = 0
    suite.Skin.ApplySuiteShapes("rounded", "rounded", 4, 1, true, true, 4)
    suite.Skin.ApplySuiteShapes("rounded", "rounded", 2, 1, true, true, 2)
    suite.Skin.ApplySuiteShapes("slanted", "rounded", 3, 2, true, true, 1)
    Flush()
    Check(shellPaints == 1, "slider steps in the same frame were not coalesced")
    local slanted, subtle = shell.geometry, button.geometry
    Check(slanted.shape == "slant2" and subtle.shape ~= "pill", "independent window and control strengths were lost")
    suite.Skin.ApplySuiteShapes("slanted", "rounded", 3, 2, true, true, 5)
    Combat(true)
    Flush()
    Check(button.geometry == subtle, "a queued shape repainted after combat started")
    Combat(false)
    Flush()
    Check(shell.geometry == slanted and button.geometry.shape == "pill", "control-only change did not resume after combat")
    Check(shellPaints == 1 and panelPaints == 0, "control-only change repainted the window or an unrelated panel")
    suite.Skin.ApplySuiteShapes("square", "square", 5, 1, true, true)
    Flush()
    Check(shell.geometry.shape == "square" and button.geometry.shape == "square", "Square left the menu shaped")
    MapkoSkin, MSUFSuite = nil, nil
end
menu:InitButtons()
Check(NS.GameMenuSkin.Disable(menu, "combat-menu"), "Game Menu disable failed")
pool.active = {}
savedWrites, reads = writes, enumerations
Flush()
Check(writes == savedWrites, "disabled menu's queued callback performed cosmetic writes")
menu:InitButtons()
Check(writes == savedWrites and reads == enumerations and #pending == 0, "disabled menu performed a skin pass")
Check(fixture.ForeignWrites() == 0, "skin changed native frame geometry")
print("suite_skin_game_menu_combat_contract: " .. checks .. " checks passed, " .. #variants
    .. " palettes/looks (" .. tostring(arg[2] or "Mainline") .. ")")
