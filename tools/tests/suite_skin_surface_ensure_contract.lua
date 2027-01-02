-- Hooks that run per row initialization or per native update (Auction House
-- rows while scrolling, damage meter rows, paper doll slot and stats
-- updates) attach through Surface.Ensure: a surface that already shows its
-- spec, visible and painted for the current generation, costs no paint.
-- Surface.Attach keeps repainting fully. Real Defaults, Theme, Safety,
-- Registry, Geometry, Surface, AdapterKit, Commerce, DamageMeter and
-- PaperDollChrome.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
local locked = false
InCombatLockdown = function() return locked end
Enum = { UITextureSliceMode = { Stretched = 1 } }
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
C_Timer = { After = function(_, callback) callback() end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)

local paints = 0
local function Texture()
    local texture = { shown = true }
    for _, method in ipairs({ "SetTexture", "SetVertexColor", "SetGradient", "ClearTextureSlice",
        "SetTextureSliceMargins", "SetTextureSliceMode" }) do
        texture[method] = function() paints = paints + 1 end
    end
    function texture:SetVertexColor(_, _, _, alpha)
        paints = paints + 1
        self.vertexAlpha = alpha
    end
    function texture:SetGradient(_, first, last)
        paints = paints + 1
        self.gradientStartAlpha, self.gradientEndAlpha = first.a, last.a
    end
    function texture:Show() self.shown = true end
    function texture:Hide() self.shown = false end
    function texture:ClearAllPoints() end
    function texture:SetPoint() end
    function texture:SetDrawLayer() end
    texture.SetAllPoints, texture.AddMaskTexture = Noop, Noop
    function texture:GetAlpha() return self.alpha or 1 end
    function texture:SetAlpha(a) self.alpha = a end
    function texture:IsShown() return self.shown end
    function texture:SetShown(shown) self.shown = shown end
    return texture
end
local function Target(objectType)
    local target = {}
    function target:IsForbidden() return false end
    function target:IsProtected() return false, false end
    function target:GetObjectType() return objectType or "Frame" end
    function target:GetParent() return nil end
    function target:CreateTexture() return Texture() end
    function target:HookScript() end
    return target
end

local NS = {
    path = "",
    Client = { isForever = arg[2] == "Forever" },
    IsCombatLocked = function() return locked end,
    BlizzardYellow = { TrackFrame = Noop },
}
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", NS)
NS.DB = NS.CopyValue(NS.Defaults)
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Core/Theme.lua",
    "Rendering/Geometry.lua", "Rendering/Surface.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end
-- A recycled row can reapply its tint and visibility without resetting its
-- owned nine-slice. Native button slots can be rewritten by Blizzard.
local function CheckShapeReuse()
    local texture, another = Texture(), Texture()
    local geometry = { slice = true, margins = { 2, 3, 4, 5 } }
    local configure = NS.Geometry.ConfigureShape
    local before = paints
    local clear, margins = texture.ClearTextureSlice, texture.SetTextureSliceMargins
    function texture:ClearTextureSlice()
        self.sliceBottom = nil
        clear(self)
    end
    function texture:SetTextureSliceMargins(left, top, right, bottom)
        self.sliceBottom = bottom
        margins(self, left, top, right, bottom)
    end
    -- A fresh owned texture has no prior slice to clear. A changed slice still costs four calls.
    configure(texture, "first", geometry)
    Check(paints - before == 3 and texture.sliceBottom == 5, "first shape did not configure its slice")
    configure(texture, "first", geometry)
    Check(paints - before == 3, "stable owned shape rewrote its slice")
    configure(another, "first", geometry)
    Check(paints - before == 6, "a different texture reused the first texture's shape")
    geometry.margins[4] = 6
    configure(texture, "first", geometry)
    Check(paints - before == 10 and texture.sliceBottom == 6, "changed slice margin was ignored")
    geometry.slice = false
    configure(texture, "first", geometry)
    Check(paints - before == 12 and texture.sliceBottom == nil, "disabling the slice did not clear it")
    configure(texture, "second", geometry)
    Check(paints - before == 14, "changed asset was ignored")
    configure(another, "first", geometry, true)
    configure(another, "first", geometry, true)
    Check(paints - before == 18, "native button slot stopped restoring its shape")
end
CheckShapeReuse()

local Surface = NS.Surface

do
    local oldDB, media = NS.DB, NS.SharedMedia
    -- A real zero-delay timer fires after all listeners have invalidated their
    -- tokens. This block also proves the whole batch schedules just one paint.
    local after, pending = C_Timer.After
    C_Timer.After = function(_, callback)
        Check(not pending, "queued duplicate dropdown repaint")
        pending = callback
    end
    local function NextFrame()
        local callback = assert(pending, "no queued menu refresh")
        pending = nil
        callback()
    end
    NS.DB = NS.CopyValue(oldDB)
    local theme = NS.DB.theme
    theme.solidSurfaces, theme.materialDepth = true, .3
    NS.SharedMedia = { DropdownTexture = function() return "Linen.blp" end }
    local menu, window = Target(), Target()
    menu.CreateMaskTexture = menu.CreateTexture
    local spec = { role = "popup", appearanceToken = "dropdown", resolveFill = NS.DropdownFill }
    local normal = Surface.Ensure(window, { role = "popup" })
    local generation = normal.tokens.paint
    local state = Surface.Ensure(menu, spec)
    Check(state.geometry.shape == "round" and state.geometry.radius == 8 and state.gradientFrom.a < 1 and state.gradientTo.a < 1
        and not state.pattern and not normal.gradientFrom, "factory glass inherited opaque panels or changed a regular popup")
    Check(NS.Theme.SetAppearance("dropdownTexture", "background:Linen") and NS.Theme.SetAppearance("dropdownStyle", "square"),
        "dropdown material setter refused valid choices")
    NextFrame()
    Check(state.geometry.shape == "square" and state.patternActive and state.patternShape == state.geometry
        and normal.tokens.paint == generation and not normal.pattern, "dropdown change affected other surfaces or missed its texture")
    local pattern, mask = state.pattern, state.patternMask
    Check(NS.Theme.StyleProfile(NS.DB, "modernUI2010") and theme.dropdownStyle == "glass", "ModernUI2010 did not select glass")
    theme.materialDepth = .3
    NS.Registry.RefreshToken("dropdown")
    Check(state.depth and state.depth.shown, "menu depth fixture did not start with the inner line")
    Check(state.geometry.shape == "round" and state.pattern == pattern and state.patternMask == mask and state.pattern.vertexAlpha < 1
        and state.patternShape == state.geometry and state.gradientTo.a < 1, "ModernUI2010 lost glass or reallocated the texture")
    local before = paints
    for i = 1, 100 do Surface.Ensure(menu, spec) end
    Check(paints == before, "unchanged pooled dropdown repainted on reopen")
    local set = NS.Theme.SetAppearance
    local popup = theme.colors.popup[1]
    Check(set("dropdownRadius", 0) and set("dropdownBorder", 0) and set("dropdownOpacity", .5)
        and set("dropdownGlassStrength", .5) and set("dropdownDirection", "HORIZONTAL")
        and set("dropdownTextureOpacity", .4) and set("dropdownColorSource", "dropdown"), "independent menu settings refused")
    Check(NS.Theme.SetColor("dropdown", .4, .2, .1, .8), "dropdown tint refused")
    NextFrame()
    local r, _, _, a, top, _, _, finish, gradient, direction = NS.DropdownFill()
    Check(state.geometry.shape == "square" and not state.geometry.edge and state.patternShape == state.geometry
        and state.pattern == pattern and state.patternMask == mask, "square glass lost its mask or retained its border")
    Check(not state.depth or not state.depth.shown, "borderless menu retained its inner depth line")
    Check(gradient and direction == "HORIZONTAL" and r < .4 and top > .4 and finish < a and a <= .4
        and theme.colors.popup[1] == popup and normal.tokens.paint == generation, "independent glass changed the shared popup")
    Check(math.abs(pattern.vertexAlpha - .16) < .00001, "texture did not follow opacity and tint")
    before = paints
    for i = 1, 100 do Surface.Ensure(menu, spec) end
    Check(paints == before, "custom square glass repainted on reopen")
    local peer = Target()
    peer.CreateMaskTexture = peer.CreateTexture
    local second = Surface.Ensure(peer, spec)
    Check(state.gradientFrom == second.gradientFrom and state.gradientTo == second.gradientTo, "same menu gradient allocated twice")
    state.closedMenu, second.closedMenu = true, true
    before = paints
    Check(set("dropdownTextureOpacity", 0) and set("dropdownRadius", 12) and set("dropdownBorder", 2)
        and set("dropdownStyle", "square"), "rounded solid refused")
    NextFrame()
    Check(state.stale and paints == before, "hidden menu repainted on a slider change")
    Surface.Ensure(menu, spec)
    state.closedMenu = nil
    Check(not state.patternActive and not pattern.shown and state.geometry.radius == 12 and state.geometry.border == 2,
        "rounded solid or zero texture opacity ignored")
    theme.solidSurfaces, theme.gradient, theme.gradientStrength = true, true, 1
    Check(set("dropdownStyle", "theme") and set("dropdownTextureOpacity", .36), "theme overrides refused")
    NextFrame()
    Check(state.geometry.radius == 12 and state.pattern == pattern and state.patternActive and state.gradientFrom.a == .4 and state.gradientTo.a == .4,
        "theme ignored menu opacity or radius")
    Check(set("dropdownOpacity", 0) and set("dropdownBorder", 0), "fully transparent menu refused")
    NextFrame()
    Check(not state.patternActive and not state.depth.shown and state.gradientFrom.a == 0 and state.gradientTo.a == 0,
        "zero opacity and border left a menu layer")
    Check(set("dropdownOpacity", .5), "restore menu opacity")
    Check(not set("dropdownRadius", 7) and not set("dropdownBorder", 8) and not set("dropdownColorSource", "title")
        and not set("dropdownDirection", "DIAGONAL"), "unknown menu options accepted")
    Check(not NS.Theme.SetAppearance("dropdownStyle", "invented") and not NS.Theme.SetAppearance("dropdownTexture", "bogus"),
        "invalid menu material accepted")
    locked = true
    Check(not set("dropdownOpacity", .95) and theme.dropdownOpacity == .5, "menu settings changed in combat")
    locked = false
    NS.Theme.SetAppearance("dropdownTexture", "")
    NextFrame()
    Check(not state.patternActive and not pattern.shown, "texture remained after selecting None")
    C_Timer.After = after
    NS.DB, NS.SharedMedia = oldDB, media
end

-- New rows in the same menu use the exact same material colors. Count only
-- colors: the per-row paint still writes the gradient on every texture.
do
    local create, created, writes = CreateColor, 0, 0
    CreateColor = function(...)
        created = created + 1
        return create(...)
    end
    local surface = { spec = {} }
    local texture = { SetVertexColor = Noop }
    function texture:SetGradient(direction, first, last)
        writes = writes + 1
        self.direction, self.first, self.last = direction, first, last
    end
    local theme, material = NS.DB.theme, NS.Theme.GetMaterial("panel")
    local oldGradient, oldStrength, oldOpacity = theme.gradient, theme.gradientStrength, theme.panelOpacity
    theme.gradient, theme.gradientStrength, theme.panelOpacity = true, .713, .617
    local rows = {}
    for i = 1, 456 do rows[i] = { spec = {} } end
    for i = 1, #rows do Surface.PaintFill(texture, material, rows[i]) end
    local first, last = texture.first, texture.last
    local firstAlpha, lastAlpha = first.a, last.a
    print(("456 panel paints: %d colors, %d gradients"):format(created, writes))
    Check(created <= 2 and writes == #rows, "cold rows allocated gradient colors per surface")
    theme.panelOpacity = .283
    Surface.PaintFill(texture, material, surface)
    Check(texture.first.a ~= firstAlpha and texture.last.a ~= lastAlpha and first.a == firstAlpha and last.a == lastAlpha,
        "a changed opacity mutated colors still used by other rows")
    local afterChange = created
    for i = 1, #rows do Surface.PaintFill(texture, material, rows[i]) end
    Check(created == afterChange, "an opacity edit allocated identical colors for each updated surface")
    local custom = { spec = { resolveFill = function() return .3, .4, .5, .6, .7, .8, .9, .1, true, "HORIZONTAL" end } }
    Surface.PaintFill(texture, material, custom)
    Check(texture.direction == "HORIZONTAL" and texture.first.a == .6 and texture.last.b == .9,
        "custom surface shading reused a theme color")
    local alternate = { spec = { fillAlphaScale = .4 } }
    Surface.PaintFill(texture, material, alternate)
    local bothVariants = created
    for i = 1, 10 do
        Surface.PaintFill(texture, material, rows[1])
        Surface.PaintFill(texture, material, alternate)
    end
    Check(created == bothVariants, "alternating panel opacities discarded their existing colors")
    local prepared = Surface.PrepareFill(material, rows[1].spec)
    Surface.PaintFill(texture, material, { spec = {} }, nil, prepared)
    Check(texture.first ~= rows[1].gradientFrom and texture.last ~= rows[1].gradientTo,
        "a caller's prepared fill shared mutable state with a material")
    theme.gradient = false
    Surface.PaintFill(texture, material, rows[1])
    Check(texture.first == texture.last and texture.first.a ~= firstAlpha, "unshading left a stale gradient")
    theme.gradient, theme.gradientStrength, theme.panelOpacity = oldGradient, oldStrength, oldOpacity
    CreateColor = create
end
-- Prepare geometry and real materials without exposing any layer, even if the
-- parent changes protection before its deferred first show is allowed to run.
do
    local root, control, spec = Target(), Target(), { role = "shell", inset = 1 }
    local prepared = assert(Surface.Ensure(root, spec, true))
    Check(not Surface.Ensure(root, { role = "panel" }, true) and prepared.spec == spec,
        "a second owner claimed another pending material")
    local normal = assert(Surface.Ensure(control, spec))
    Check(prepared.preparedShell and not prepared.fill.shown and not prepared.edge.shown
        and (not prepared.depth or not prepared.depth.shown), "prepared shell exposed native layers")
    Surface.Refresh(root)
    Check(not prepared.fill.shown and not prepared.edge.shown and (not prepared.depth or not prepared.depth.shown),
        "refresh exposed a deferred native surface")
    function root:IsProtected() return true, true end
    local before = paints
    Check(not Surface.Ensure(root, spec) and paints == before and not prepared.fill.shown,
        "a protected first reveal repainted or exposed the prepared root")
    function root:IsProtected() return false, false end
    Check(Surface.Ensure(root, spec) == prepared and not prepared.preparedShell and paints == before
        and prepared.fill.shown == normal.fill.shown and prepared.edge.shown == normal.edge.shown
        and (not normal.depth or normal.depth.shown == prepared.depth.shown),
        "first allowed reveal repeated painting or discarded prepared layer policy")
    Check(not Surface.Ensure(root, spec, true) and prepared.fill.shown == normal.fill.shown,
        "preparation stole or concealed a previously adopted surface")
end
local spec = { role = "card", radius = 4, inset = 1, listItem = true }

local row = Target()
Check(Surface.Ensure(row, spec) ~= nil and paints > 0, "the first Ensure did not paint the row")
paints = 0
for _ = 1, 100 do Surface.Ensure(row, spec) end
Check(paints == 0, ("a current row surface was painted again %d times by row initialization"):format(paints))
for _, domain in ipairs({ "chatColor", "readability", "tooltipStyle" }) do
    NS.Registry.NotifyListeners(domain, "unrelated")
    Surface.Ensure(row, spec)
    Check(paints == 0, domain .. " expired an unrelated material")
end
NS.Registry.NotifyListeners("color", "buttonFill")
Surface.Ensure(row, spec)
Check(paints == 0, "button color expired a card")
-- A settings change makes the next Ensure paint once.
NS.Registry.NotifyListeners("color", "card")
Surface.Ensure(row, spec)
Check(paints > 0, "a row kept its old paint after a settings change")
paints = 0
Surface.Ensure(row, spec)
Check(paints == 0, "a repainted row was painted again")
-- A hidden surface is shown and painted again.
Surface.SetVisible(row, false)
paints = 0
Surface.Ensure(row, spec)
Check(paints > 0 and NS.Registry.GetSurface(row).visible == true, "Ensure left a hidden surface hidden")
-- Another spec paints; Attach always paints (callers that rewrite a spec
-- table in place rely on it).
paints = 0
Surface.Ensure(row, { role = "panel", radius = 4, inset = 1, listItem = true })
Check(paints > 0, "a new spec was not painted")
local current = NS.Registry.GetSurface(row).spec
paints = 0
current.inset = 2
Surface.Attach(row, current)
Check(paints > 0, "Attach skipped the repaint of a spec rewritten in place")
-- A tab that mirrors Blizzard's selection is painted every time.
local tab = Target("Button")
Surface.Ensure(tab, spec)
Surface.SetNativeStateSync(tab, true)
paints = 0
Surface.Ensure(tab, spec)
Check(paints > 0, "a surface that mirrors native selection skipped its repaint")

-- Selection hooks call SetActive per row initialization and per native
-- refresh: the same state on a current surface costs no native paint call;
-- a new state, or the first call after a settings change, paints once.
-- Budget: 50 unchanged calls, 0 native paint calls (was one full paint each).
local selectable = Target("Button")
Surface.Attach(selectable, spec)
Surface.SetActive(selectable, true)
paints = 0
for _ = 1, 50 do Surface.SetActive(selectable, true) end
Check(paints == 0, ("an unchanged selection was painted again %d times"):format(paints))
Surface.SetActive(selectable, false)
Check(paints > 0 and NS.Registry.GetSurface(selectable).active == false, "a new selection state was not painted")
NS.Registry.NotifyListeners("color", "borderSoft")
paints = 0
Surface.SetActive(selectable, false)
Check(paints > 0, "SetActive kept a stale paint after a settings change")
paints = 0
Surface.SetActive(selectable, false)
Check(paints == 0, "SetActive painted a current surface twice")
Surface.SetNativeStateSync(selectable, true)
Surface.SetActive(selectable, false)
Check(paints > 0, "SetActive skipped a surface that mirrors native selection")
Surface.SetNativeStateSync(selectable, false)

-- Reading surfaces keep both ends opaque across gradient settings, while
-- an ordinary panel continues to use the configured panel opacity.
local opacity, gradient = NS.DB.theme.panelOpacity, NS.DB.theme.gradient
NS.DB.theme.panelOpacity = 0.3
NS.DB.theme.gradient = false
local readingPanel = Target()
local ordinaryPanel = Target()
Surface.Attach(readingPanel, { role = "panel", opaqueFill = true, keepGlassFill = true })
Surface.Attach(ordinaryPanel, { role = "panel" })
local readingFill = NS.Registry.GetSurface(readingPanel).fill
local ordinaryFill = NS.Registry.GetSurface(ordinaryPanel).fill
Check(readingFill.vertexAlpha == 1, "solid reading surface let the world show through")
Check(ordinaryFill.vertexAlpha < 1, "normal surfaces lost their configured transparency")
NS.DB.theme.gradient = true
Surface.Refresh(readingPanel)
Check(readingFill.gradientStartAlpha == 1 and readingFill.gradientEndAlpha == 1,
    "a reading gradient let the world show through")
NS.DB.theme.panelOpacity, NS.DB.theme.gradient = opacity, gradient

if NS.Client.isForever then
    local rootFrame, child = Target(), Target()
    function child:GetParent() return rootFrame end
    local window = Surface.Attach(rootFrame, { role = "shell", radius = 4 })
    local content = Surface.Attach(child, { role = "panel", radius = 4 })
    local theme = NS.DB.theme
    local shell, background, ink = theme.shellOpacity, theme.colors.background, theme.colors.ink
    theme.colors.background, theme.colors.ink = { .031, .043, .051, .92 }, { .031, .043, .051, .92 }
    NS.Theme.SetAppearance("shellOpacity", .9)
    Check(theme.look == "custom" and Surface.UsesGlassCompositing(), "editing a translucent shell disabled Glass compositing")
    theme.colors.background, theme.colors.ink = { .08, .09, .1, 1 }, { .08, .09, .1, 1 }
    NS.Theme.SetAppearance("shellOpacity", 1)
    Check(not Surface.UsesGlassCompositing(), "the actual opaque shell was classified as Glass")
    theme.shellOpacity, theme.colors.background, theme.colors.ink = shell, background, ink
    NS.Theme.SetAppearance("shellOpacity", 0.5)
    NS.Theme.SetAppearance("gradient", false)
    NS.Theme.SetGeometry("radius", 12)
    Check(window.geometry.radius == 12 and content.geometry.radius == 4, "Forever window ignored global radius")
    NS.Theme.SetAppearance("panelOpacity", 0.85)
    local before = content.fill.vertexAlpha
    NS.Theme.SetAppearance("panelOpacity", 0.4)
    Check(content.fill.shown and content.fill.vertexAlpha < before, "Forever glass masked content opacity")
end

-- An independent window opening cannot change this window's paint. A glass
-- panel, however, follows the public parent chain even when Blizzard reparents
-- an existing container without a Suite attach/visibility or settings event.
do
    local theme = NS.DB.theme
    local opacity = theme.shellOpacity
    NS.Theme.SetAppearance("shellOpacity", .35)
    Check(Surface.UsesGlassCompositing(), "fixture needs a translucent shell")
    local rootA, middle, leaf, row, other = Target(), Target(), Target(), Target(), Target()
    local parent, parentReads = rootA, 0
    function leaf:GetParent() return middle end
    function middle:GetParent() return parent end
    function row:GetParent() parentReads = parentReads + 1; return rootA end
    local childSpec = { role = "panel", keepGlassFill = false }
    local shellSpec = { role = "shell" }
    local child = Surface.Attach(leaf, childSpec)
    local rowSpec = { role = "card", listItem = true }
    local rows = { row }
    for i = 2, 32 do rows[i] = Target() end
    for _, visibleRow in ipairs(rows) do Surface.Attach(visibleRow, rowSpec) end
    Surface.Attach(other, shellSpec)
    local before, instructions = paints, 0
    debug.sethook(function() instructions = instructions + 100 end, "", 100)
    Surface.Ensure(leaf, childSpec)
    for _, visibleRow in ipairs(rows) do Surface.Ensure(visibleRow, rowSpec) end
    debug.sethook()
    print(("After an independent window attach, 32 rows and one panel: %d material writes, %d sampled instructions")
        :format(paints - before, instructions))
    Check(paints == before and parentReads == 0, "an unrelated window rematerialized another window or queried a row's ancestry")
    Check(child.fill.shown, "glass panel without a filled ancestor lost its fill")
    Surface.Attach(rootA, shellSpec)
    Surface.Ensure(leaf, childSpec)
    Check(not child.fill.shown, "a late structural ancestor did not flatten its glass descendant")
    Surface.SetVisible(rootA, false)
    Surface.Ensure(leaf, childSpec)
    Check(child.fill.shown, "hiding the structural ancestor left its glass descendant flattened")
    Surface.SetVisible(rootA, true)
    Surface.Ensure(leaf, childSpec)
    Check(not child.fill.shown, "showing the structural ancestor lost the nested glass correction")
    parent = nil
    Surface.Ensure(leaf, childSpec)
    Check(child.fill.shown, "reparenting an intermediate native container retained a stale base")
    parent = rootA
    shellSpec.fillVisible = false
    Surface.Attach(rootA, shellSpec)
    Surface.Ensure(leaf, childSpec)
    Check(child.fill.shown, "an edge-only ancestor suppressed its child's fill")
    shellSpec.fillVisible = true
    Surface.Attach(rootA, shellSpec)
    Surface.Ensure(leaf, childSpec)
    Check(not child.fill.shown, "a filling ancestor with the same spec identity was missed")
    local switchSpec = { role = "button", activeRole = "panel" }
    Surface.Attach(rootA, switchSpec)
    Surface.Ensure(leaf, childSpec)
    Check(child.fill.shown, "a nonstructural ancestor suppressed its child")
    Surface.SetActive(rootA, true)
    Surface.Ensure(leaf, childSpec)
    Check(not child.fill.shown, "the active structural role did not flatten its child")
    local chain = {}
    for i = 1, 13 do
        local nextParent = chain[i - 1] or rootA
        chain[i] = Target()
        chain[i].GetParent = function() return nextParent end
    end
    parent = chain[9] -- leaf -> middle -> nine plain containers -> root
    Surface.Ensure(leaf, childSpec)
    Check(not child.fill.shown, "a structural ancestor inside the supported depth was ignored")
    parent = chain[12]
    Surface.Ensure(leaf, childSpec)
    Check(child.fill.shown, "a structural ancestor past the supported depth changed the glass")
    local current = paints
    NS.Registry.NotifyListeners("profile", "changed")
    Surface.Ensure(row, rowSpec)
    Check(paints > current, "real profile change reused an obsolete row")
    NS.Theme.SetAppearance("shellOpacity", opacity)
end

-- Closed, unprotected, named UIParent-child windows with a native OnShow
-- defer look/color repaints until their OnShow fires, then flush Surface and
-- registered root listeners synchronously. Open, unnamed, protected or
-- disabled-skin targets still repaint eagerly.
do
    local uiParent = Target()
    UIParent = uiParent
    local function Window(name, opts)
        opts = opts or {}
        local win = { name = name, shown = opts.shown ~= false, protected = opts.protected == true,
            explicit = opts.explicit == true, scripts = opts.noShow and {} or { OnShow = Noop }, hooks = {} }
        function win:IsForbidden() return false end
        function win:IsProtected() return self.protected, self.explicit end
        function win:GetObjectType() return "Frame" end
        function win:GetParent() return uiParent end
        function win:GetName() return self.name end
        function win:IsVisible() return self.shown end
        function win:HasScript(script) return self.scripts[script] ~= nil end
        function win:GetScript(script) return self.scripts[script] end
        function win:HookScript(script, fn)
            local list = self.hooks[script] or {}
            list[#list + 1] = fn
            self.hooks[script] = list
        end
        function win:CreateTexture() return Texture() end
        function win:Show()
            self.shown = true
            for _, fn in ipairs(self.hooks.OnShow or {}) do fn(self) end
        end
        if name then _G[name] = win end
        return win
    end
    local function Child(parent)
        local child = Target()
        function child:GetParent() return parent end
        return child
    end
    local closedWin = Window("MSUFClosedDeferWindow", { shown = false })
    local openWin = Window("MSUFOpenEagerWindow", { shown = true })
    local protectedWin = Window("MSUFProtectedDeferWindow", { shown = false, protected = true, explicit = true })
    local implicitWin = Window("MSUFImplicitDeferWindow", { shown = false, protected = true, explicit = false })
    local unnamedWin = Window(nil, { shown = false })
    local closedChild = Child(closedWin)
    local openChild = Child(openWin)
    local protectedChild = Child(protectedWin)
    local implicitChild = Child(implicitWin)
    local unnamedChild = Child(unnamedWin)
    local flushCount = 0
    NS.Registry.RegisterRootFlush(function(root)
        if root == closedWin then flushCount = flushCount + 1 end
    end)
    Surface.Attach(closedChild, spec)
    Surface.Attach(openChild, spec)
    Surface.Attach(protectedChild, spec)
    Surface.Attach(implicitChild, spec)
    Surface.Attach(unnamedChild, spec)
    local closedState = NS.Registry.GetSurface(closedChild)
    local openState = NS.Registry.GetSurface(openChild)
    local closedPaints, openPaints, protPaints, implPaints, unnamedPaints = 0, 0, 0, 0, 0
    local origClosed, origOpen = closedState.refresh, openState.refresh
    local protState, unnamedState = NS.Registry.GetSurface(protectedChild), NS.Registry.GetSurface(unnamedChild)
    local implState = NS.Registry.GetSurface(implicitChild)
    local origProt, origImpl, origUnnamed = protState.refresh, implState.refresh, unnamedState.refresh
    closedState.refresh = function(s) closedPaints = closedPaints + 1; return origClosed(s) end
    openState.refresh = function(s) openPaints = openPaints + 1; return origOpen(s) end
    protState.refresh = function(s) protPaints = protPaints + 1; return origProt(s) end
    implState.refresh = function(s) implPaints = implPaints + 1; return origImpl(s) end
    unnamedState.refresh = function(s) unnamedPaints = unnamedPaints + 1; return origUnnamed(s) end

    Check(NS.Registry.RefreshAll(), "RefreshAll refused out of combat")
    Check(closedPaints == 0 and closedState.stale == true and implPaints == 0 and implState.stale == true,
        "closed named window painted eagerly")
    Check(openPaints == 1 and protPaints == 1 and unnamedPaints == 1,
        "open, explicitly protected or unnamed window was deferred")
    Check(flushCount == 0, "root flush ran before closed window opened")
    closedWin:Show()
    implicitWin:Show()
    Check(closedPaints == 1 and closedState.stale == nil and implPaints == 1 and implState.stale == nil and flushCount == 1,
        "closed window OnShow did not flush stale surface and root listeners")
    closedWin.shown = false
    closedWin:Show()
    Check(closedPaints == 1, "clean closed window repainted again on reopen")

    -- An unprotected window opened in combat paints at once. A protected one, and
    -- the Forever mailbox before its protected reading emote, wait for its end.
    local jobs, mailOpen, flushed, scheduled = {}, false, nil, 0
    NS.CombatGate = { RunOrDefer = function(key, job)
        scheduled = scheduled + 1
        jobs[key] = job
    end }
    NS.WindowControlPolicy = { MailIsOpen = function() return mailOpen end }
    local function EndCombat()
        locked, mailOpen = false, false
        for key, job in pairs(jobs) do jobs[key] = nil job() end
    end
    closedWin.shown, implicitWin.shown = false, false
    NS.Registry.RefreshAll()
    Check(closedPaints == 1 and closedState.stale == true and implState.stale == true, "closed window was painted at the change")
    locked, flushed = true, flushCount
    closedWin:Show()
    implicitWin:Show()
    implicitWin.shown = false
    implicitWin:Show()
    Check(scheduled == 1, "repeated protected opens did not share one combat replay")
    Check(closedPaints == 2 and closedState.stale == nil and flushCount == flushed + 1,
        "an unprotected window opened in combat kept its old colors")
    Check(implPaints == 1 and implState.stale == true, "a protected window was painted in combat")
    EndCombat()
    Check(implPaints == 2 and implState.stale == nil and closedPaints == 2, "a protected window missed its repaint after combat")
    closedWin.shown, implicitWin.shown = false, false
    NS.Registry.RefreshAll()
    locked, mailOpen = true, true
    closedWin:Show()
    Check(closedPaints == 2 and closedState.stale == true, "the opening Forever mailbox was painted in combat")
    EndCombat()
    Check(closedPaints == 3 and closedState.stale == nil, "the mailbox missed its repaint after combat")
    closedPaints = 1

    -- Master skin disable must not defer repaints.
    closedWin.shown = false
    local wasEnabled = NS.DB.enabled
    NS.DB.enabled = false
    NS.Registry.RefreshAll()
    Check(closedPaints == 2 and closedState.stale == nil, "disabled skin deferred closed-window refresh")
    NS.DB.enabled = wasEnabled
    _G.MSUFClosedDeferWindow, _G.MSUFOpenEagerWindow, _G.MSUFProtectedDeferWindow, _G.MSUFImplicitDeferWindow = nil, nil, nil, nil
    UIParent = nil
end

-- Another profile (switch, undo, reset) brings its colors without a theme setter. A full refresh
-- repaints a button's own hover, pressed and disabled art too, not only its fill and edge.
do
    local button = Target("Button")
    button.SetHighlightTexture, button.SetPushedTexture, button.SetDisabledTexture = Noop, Noop, Noop
    local state = Surface.SkinOwnedButton(button, { role = "button", ownedArt = true })
    local art = { state.highlight, state.pushed, state.disabled }
    for _, texture in ipairs(art) do function texture:SetVertexColor(red) self.red = red end end
    local previous = NS.DB
    NS.DB = NS.CopyValue(previous)
    for _, key in ipairs({ "hover", "pressed", "ink" }) do NS.DB.theme.colors[key][1] = .123 end
    NS.Registry.RefreshAll()
    Check(art[1].red == .123 and art[2].red == .123 and art[3].red == .123,
        "another profile kept a button's old hover, pressed or disabled color")
    NS.DB = previous
    NS.Registry.RefreshAll()
end

------------------------------------------------------------------ hot callers
-- Each hot path attaches through Ensure.
local ensures, attaches = 0, 0
NS.Surface = {
    Ensure = function() ensures = ensures + 1; return {} end,
    Attach = function() attaches = attaches + 1; return {} end,
    SetVisible = Noop,
}
NS.Cosmetics = { Fade = function() return true end, SuppressVertexAlpha = function() return true end }
NS.ControlSkin = { DisableOwner = Noop, MarkFixedButtonSpec = function(spec) return spec end }
NS.IconSkin = { Apply = function() return {} end }
NS.GenericWindows = { IsCategoryEnabled = function() return true end }
NS.DB.skinCategories = { economy = true, social = false }
NS.DB.hud = { damageMeterRows = true }
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
for _, file in ipairs({ "Adapters/AdapterKit.lua", "Adapters/Commerce.lua", "Adapters/DamageMeter.lua",
    "Adapters/PaperDollChrome.lua" }) do
    local override = file == "Adapters/PaperDollChrome.lua" and os.getenv("SUITE_ENSURE_CHROME_OVERRIDE")
    assert(loadfile(override or root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end
-- A Forever side tab's tile sits around its icon. The character window's tab row
-- (Forever Glass) paints the same surface with another inset, which anchors it to
-- the tab again; back on the rail the tile must return to the icon.
do
    local counted = NS.Surface
    NS.Surface = Surface
    local Kit, tab, state = NS.AdapterKit, Target(), { surfaces = {} }
    local rail = Kit.SurfaceSpec("navigation", 5, 1, false)
    local row = { role = "navigation", fillVisible = false, border = 0, radius = 2, inset = 0 }
    local places = 0
    function tab:CreateTexture()
        local texture = Texture()
        function texture:ClearAllPoints() places, self.points = places + 1, {} end
        function texture:SetPoint(...)
            self.points = self.points or {}
            self.points[#self.points + 1] = { ... }
        end
        function texture:GetPoint(index) return unpack(self.points[index]) end
        return texture
    end
    tab.Icon = Texture()
    local function Rail(step)
        local attached, surface = Kit.Ensure(state, tab, rail)
        Kit.FitSideTab(tab, surface)
        Check(attached and surface.fill.points[1][2] == tab.Icon and surface.edge.points[1][2] == tab.Icon,
            step .. ": the side tab's tile covers the whole padded tab")
        return surface
    end
    Rail("first paint")
    places = 0
    Rail("repeat")
    Check(places == 0, "an unchanged side tab placed its tile again")
    Check(Surface.Ensure(tab, row).fill.points[1][2] == tab, "the tab row left its tile on the icon")
    Rail("back from the tab row")
    NS.Surface = counted
end
-- Auction House rows Blizzard initializes while scrolling.
local callbacks = {}
local scrollBox = Target()
function scrollBox:RegisterCallback(_, callback, owner) callbacks[#callbacks + 1] = { callback, owner } end
function scrollBox:ForEachFrame() end
AuctionHouseFrame = Target()
AuctionHouseFrame.BrowseResultsFrame = { ItemList = { ScrollBox = scrollBox } }
EventUtil = { ContinueOnAddOnLoaded = Noop }
NS.Commerce.Apply("hot")
local auctionRow = Target()
ensures, attaches = 0, 0
for _ = 1, 3 do
    for _, registration in ipairs(callbacks) do registration[1](registration[2], auctionRow) end
end
Check(#callbacks == 1 and ensures == 3 and attaches == 0,
    "Auction House row initialization did not attach through Ensure")
local rowEnsures = ensures
-- Damage meter rows.
local meterRow = Target()
meterRow.StatusBar = Target()
local meterCallbacks = {}
local meterBox = Target()
function meterBox:RegisterCallback(_, callback, owner) meterCallbacks[#meterCallbacks + 1] = { callback, owner } end
function meterBox:ForEachFrame() end
local window = Target()
window.MinimizeContainer = { ScrollBox = meterBox }
function window:SetMinimized() end
local meter = Target()
function meter:ForEachSessionWindow(callback) callback(window) end
NS.WindowActionSkin = { SyncNativeVisual = function() return {} end }
NS.Checkmarks = { TrackButton = Noop }
hooksecurefunc = Noop
NS.DamageMeterSkin.Apply(meter, "meter")
rowEnsures, attaches = ensures, 0
for _ = 1, 3 do meterCallbacks[1][1](meterCallbacks[1][2], meterRow) end
Check(ensures == rowEnsures + 3 and attaches == 0, "damage meter row initialization did not attach through Ensure")
-- Paper doll slot updates.
HotPaperDoll = Target()
function HotPaperDoll:IsVisible() return self.shown ~= false end
local chrome = NS.PaperDollChrome.New({ prefix = "hot", rootName = "HotPaperDoll", slotNames = { "HotSlot" } })
local state = chrome:OwnerState("hot")
state.active = true
local slot = Target()
chrome.exactSlots[slot] = true
local slotEnsures = ensures
for _ = 1, 3 do chrome:SkinSlot(state, slot) end
Check(ensures == slotEnsures + 3, "a paper doll slot update did not attach through Ensure")
HotSlot = slot
HotPaperDoll.shown = false
slotEnsures = ensures
for _ = 1, 64 do
    chrome:SkinSlot(state, slot)
    chrome:RefreshSlot(slot)
    chrome:SkinAllSlots(state)
end
Check(ensures == slotEnsures and attaches == 0, "hidden PaperDoll updates traversed slot paint paths")
HotPaperDoll.shown = true
chrome:RefreshSlot(slot)
Check(ensures == slotEnsures + 1, "visible PaperDoll slot failed to resume Ensure")

print("Suite skin surface ensure: " .. checks .. " checks passed")
