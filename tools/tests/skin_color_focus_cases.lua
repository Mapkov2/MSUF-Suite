-- Confirm highlight routing through the host's real swatch and its grouped RGBA picker.
local P, mod, skin, M, mw, MenuWorld = ...
local ui, env = mod.nav.ui, mw.env
local preview = assert(ui.skinPreview)
local function Row(key)
    local id = "skin:color." .. key
    assert(mod.nav.Reveal(id), id)
    local row = assert(mod.allSettings.Current(ui).rowByKey[id])
    return assert(row.widgets[1])
end
local methods = mw.world.widgets.Methods
for _, name in ipairs({ "SetColorWheelTexture", "SetColorValueTexture", "SetColorRGB" }) do
    methods[name] = methods[name] or function() end
end
for _, part in ipairs({ "ColorWheelThumbTexture", "ColorValueThumbTexture" }) do
    methods["Set" .. part] = function(self, path)
        self[part] = self:CreateTexture(nil, "OVERLAY")
        self[part]:SetTexture(path)
    end
    methods["Get" .. part] = function(self) return self[part] end
end
assert(P.SkinColorFocus, "skin color highlighting did not load")
-- Forever's mock UI globals return themselves for unknown fields, including
-- .parent. Follow only real widget parents when computing mock screen scales.
local originalScale = methods.GetEffectiveScale
methods.GetEffectiveScale = function(self)
    local scale = 1
    while self do
        scale = scale * (rawget(self, "scale") or 1)
        self = rawget(self, "parent")
    end
    return scale
end
local swatch = Row("accentBright")
local gradient, strength = skin.DB.theme.gradient, skin.DB.theme.gradientStrength
skin.DB.theme.gradient, skin.DB.theme.gradientStrength = true, 1
local native = env.CreateFrame("Button", nil, env.UIParent)
native:SetSize(100, 24)
native:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 106, 52)
local state = assert(skin.Surface.SkinOwnedButton(native, { role = "buttonPrimary", useControlShape = true }, false))
local function Place(region, x)
    region.GetRect = function() return x, 52, 100, 24 end
    region.GetEffectiveScale = function() return env.UIParent:GetEffectiveScale() end
    region.GetParent = function() return native end
    region.GetFrameStrata = function() end
    region.IsVisible = function() return native:IsVisible() end
end
Place(state.edge, 106)
Place(state.fill, 206)
local previewButton = assert(skin.Registry.GetSurface(preview.hoverSample))
local previewRect = previewButton.edge.GetRect
previewButton.edge.GetRect = function() return 402, 100, 100, 24 end
local px = math.floor(402 * previewButton.edge:GetEffectiveScale() / env.UIParent:GetEffectiveScale())
local frames, create = {}, env.CreateFrame
env.CreateFrame = function(...)
    local frame = create(...)
    if frame:GetParent() == env.UIParent then frames[#frames + 1] = frame end
    return frame
end
local function Marker(x)
    for _, f in ipairs(frames) do
        if f:IsShown() and f.tint and (not x or f.x == x) then return f end
    end
end
local function Fire(widget, script) MenuWorld.FireScript(widget,script) end
assert(M.SyncExternalHistoryState())
local look, before = skin.DB.theme.look, #M.historyUndo
Fire(swatch, "OnEnter")
assert(preview.colorSample and preview.colorSample:IsShown() and preview.colorSample.key == "accentBright",
    "preview omitted Bright accent")
local driver = assert(frames[1])
local function Step() MenuWorld.FireScript(driver, "OnUpdate", .2) end
assert(Marker(106) and not Marker(106).tint:IsShown() and not Marker(209), "wrong edge target")
assert(Marker(px), "the preview button has no marker")
previewButton.edge.GetRect = previewRect
native:Hide()
Step()
assert(not Marker(106), "highlight on closed window")
native:Show()
Step()
assert(Marker(106), "highlight failed to follow reopened window")
native.IsForbidden = function() return true end
Step()
assert(not Marker(106), "forbidden target highlighted")
native.IsForbidden = nil
local rect = state.edge.GetRect
state.edge.GetRect = function() return nil, 1, 2, 3 end
Step()
assert(not Marker(106), "invalid rect highlighted")
state.edge.GetRect = rect
Fire(swatch, "OnLeave")
assert(not preview.colorSample:IsShown() and not driver:IsShown() and not Marker(), "hover remained after leave")

assert(look == skin.DB.theme.look and #M.historyUndo == before, "hover modified the profile")
-- A native white label and a title can have identical pixels. Their roles
-- must remain distinct, including after a row is recycled or an adapter wins.
do
    local oldFont, oldNormal = env.GameFontHighlight, env.GameFontNormal
    local function Font(r, g, b)
        local font = { color = {r, g, b, 1} }
        function font:GetObjectType() return "Font" end
        function font:GetTextColor() return unpack(self.color) end
        function font:SetTextColor(...) self.color = {...} end
        return font
    end
    env.GameFontHighlight = Font(1, 1, 1)
    local function Text(x, font)
        local label = Font(1, 1, 1)
        Place(label, x)
        function label:GetObjectType() return "FontString" end
        function label:GetFontObject() return font end
        return label
    end
    local label = Text(501, env.GameFontHighlight)
    native:SetFrameStrata("DIALOG")
    native:SetFrameLevel(27)
    -- FontStrings can report default layer values below their owning window.
    function label:GetFrameStrata() return "MEDIUM" end
    function label:GetFrameLevel() return 0 end
    function label:GetStringWidth() return 46 end
    function label:GetJustifyH() return "LEFT" end
    local title = Text(611, env.GameFontHighlight)
    local name = Text(722, env.GameFontHighlight)
    local foreign = Text(833, Font(1, 1, 1))
    native.Label, native.Title, native.Name, native.Description = label, title, name, foreign
    local gold = Text(944, oldNormal or Font(1, .82, 0))
    native.Text = gold
    gold:SetTextColor(1, .82, 0, 1)
    local template = Font(1, 1, 1)
    local inherited = Text(355, template)
    skin.BlizzardYellow.states[template] = { original = {1, .82, 0, 1}, applied = {1, 1, 1, 1} }
    function native:GetRegions() return label, title, name, foreign, gold, inherited end
    function native:GetNumRegions() return 6 end
    local palette = skin.DB.theme.colors
    local text, yellow = palette.text, palette.blizzardYellow
    palette.text, palette.blizzardYellow = {.12, .48, .85, 1}, {1, 1, 1, 1}
    local function Track() skin.BlizzardYellow.TrackFrame(native) end
    Track()
    assert(label.color[1] == .12, "plain Blizzard label skipped Primary text")
    assert(title.color[1] == 1 and name.color[1] == 1 and foreign.color[1] == 1, "semantic or addon text claimed")
    local primary = Row("text")
    Fire(primary, "OnEnter")
    assert(Marker(501) and Marker(501).tint:IsShown() and not Marker(611) and not Marker(944), "wrong Primary text hover")
    assert(preview.colorSample.key == "text")
    assert(Marker(501):GetFrameStrata() == "DIALOG" and Marker(501):GetFrameLevel() > 27, "label marker behind dialog")
    assert(Marker(501):GetWidth() < 60, "marker covered the whole row instead of its label")
    Fire(primary, "OnLeave")
    local system = Row("blizzardYellow")
    Fire(system, "OnEnter")
    assert(Marker(944) and Marker(355) and not Marker(501), "missing inherited gold or unrelated primary marker")
    Fire(system, "OnLeave")
    primary = Row("text")
    -- Recycle this visible Blizzard row while the last drag is waiting
    -- for a repaint. Combat starts before lockdown and ends after it.
    do
        local lock, flag = env.InCombatLockdown, env.UnitAffectingCombat
        local combat, locked = false, false
        env.UnitAffectingCombat = function() return combat end
        env.InCombatLockdown = function() return locked end
        -- Flush just the skin queue. Prior page cases have unrelated host timers.
        local Settle = skin.Registry.FlushStartupLayout
        local gate = skin.CombatGate
        local function Idle()
            assert(not driver:IsShown() and not driver:IsEventRegistered("PLAYER_REGEN_DISABLED")
                and not preview.colorSample:IsShown() and not Marker(), "combat retained a color highlight")
        end
        Settle()
        local write, writes = label.SetTextColor, 0
        function label:SetTextColor(...)
            assert(not combat, "pooled label applied an unflushed picker color during combat")
            writes = writes + 1
            write(self, ...)
        end
        local frameCount = #frames
        for i = 1, 12 do
            Fire(primary, "OnEnter")
            assert(driver:IsEventRegistered("PLAYER_REGEN_DISABLED") and Marker(501))
            combat = true
            MenuWorld.FireScript(driver, "OnEvent", "PLAYER_REGEN_DISABLED")
            Fire(primary, "OnEnter")
            Idle()
            combat = false
        end
        assert(#frames == frameCount and writes == 0 and gate.GetPendingCount() == 0, "hover accumulated work")
        local openPicker, picker = M.Widgets.OpenColorContextPicker
        M.Widgets.OpenColorContextPicker = function(...) picker = openPicker(...) return picker end
        local target = mod.adapter.HostColor("skin:color.text")
        assert(P.OpenRuleColors(primary, "Colors", "skinning", {}, nil, function() return { target } end))
        M.Widgets.OpenColorContextPicker = openPicker
        picker:Apply(.21, .29, .41)
        Settle()
        assert(label.color[1] == .21 and writes == 1, "primary text did not follow the picker live")
        for i = 1, 16 do picker:Apply(.21 + i / 100, .24, .93) end
        picker:Apply(.47, .24, .93)
        combat = true
        MenuWorld.FireScript(driver, "OnEvent", "PLAYER_REGEN_DISABLED")
        picker:Finish(false)
        Track()
        locked = true
        Settle()
        for i = 1, 12 do
            Fire(primary, "OnEnter")
            assert(not target.set(.66, .5, .1, 1) and not skin.Theme.SetClassColor("text", true))
            skin.BlizzardYellow.TrackFrames({native}, 1)
        end
        Idle()
        assert(writes == 1 and palette.text[1] == .47 and gate.IsPending("registry:queued")
            and gate.GetPendingCount() == 1, "color batch leaked or multiplied during combat")
        combat, locked = false, false
        mw.world:FireEvent("PLAYER_REGEN_ENABLED")
        Settle()
        assert(writes == 2 and label.color[1] == .47 and gold.color[2] == 1, "final color did not resume once")
        assert(gate.GetPendingCount() == 0 and not skin.Registry.beforeColorFlush, "color batch survived combat")
        label.SetTextColor = write
        env.InCombatLockdown, env.UnitAffectingCombat = lock, flag
    end
    native.IsEnabled = function() return false end
    Track()
    assert(label.color[1] == 1, "disabled parent retained an untracked Primary text tint")
    native.IsEnabled = function() return true end
    Track()
    assert(label.color[1] == .47, "re-enabled row did not reacquire its label")
    label:SetTextColor(.5, .5, .5, 1)
    Fire(primary, "OnEnter")
    assert(not Marker(501), "overwritten row marked as primary")
    Track()
    assert(label.color[1] == .5, "disabled row recolored")
    label:SetTextColor(1, 1, 1, 1)
    skin.BlizzardYellow.TrackFrames({native}, 1)
    Step()
    assert(label.color[1] == .47 and Marker(501), "recycled label not picked up")
    label.GetAlpha = function() return 0 end
    Step()
    assert(not Marker(501), "transparent label highlighted")
    label.GetAlpha = nil
    label.GetStringWidth = function() return 0 end
    Step()
    assert(not Marker(501), "empty text column highlighted")
    label.GetStringWidth = nil
    local set = skin.AdapterKit.NewTextColors()
    skin.AdapterKit.SetTextColor(set, label, "title")
    Track()
    Step()
    assert(not Marker(501), "explicit title also shown as primary")
    Fire(primary, "OnLeave")
    skin.AdapterKit.RestoreTextColors(set)
    assert(label.color[1] == 1, "adapter did not restore native white")
    Track()
    skin.BlizzardYellow.Restore()
    assert(label.color[1] == 1 and gold.color[2] == .82, "native text restoration failed")
    Track()
    function gold:GetFontObject() return env.GameFontHighlight end
    gold:SetTextColor(1, 1, 1, 1)
    Track()
    assert(gold.color[1] == .47, "pooled label kept its old gold role after changing to white Highlight")
    skin.BlizzardYellow.Restore()
    assert(gold.color[2] == 1, "pooled label restored to its former template")
    -- Blizzard_Settings_Shared uses gold for ordinary rows, resets fonts
    -- when selection changes and shares controls across categories.
    do
        local oldEvents, oldGroup, oldList = env.EventRegistry, env.ButtonGroupBaseMixin, env.ScrollBoxListMixin
        local oldHook = env.hooksecurefunc
        local function Box(rows)
            local box = {}
            function box:ForEachFrame(visit) for _, row in ipairs(rows) do visit(row) end end
            function box:RegisterCallback(event, callback, owner)
                self[event] = function(...) return callback(owner, ...) end
            end
            function box:UnregisterCallback(event) self[event] = nil end
            return box
        end
        env.hooksecurefunc = function(object, method, callback)
            local prev = object[method]
            object[method] = function(...) prev(...) callback(...) end
        end
        env.EventRegistry, env.ButtonGroupBaseMixin = Box({}), { Event = { Selected = "tab" } }
        env.ScrollBoxListMixin = { Event = { OnInitializedFrame = "row" } }
        local function Gold(x)
            local f = Text(x, oldNormal)
            f:SetTextColor(1, .82, 0, 1)
            return f
        end
        local category, tab, slider = { Label = Gold(405) }, { Text = Gold(415) }, { RightText = Gold(425) }
        local readout = slider.RightText
        readout.vertex = { 1, .82, 0, 1 }
        function readout:GetVertexColor() return unpack(self.vertex) end
        function readout:SetVertexColor(...) self.vertex = {...} end
        function category:UpdateStateInternal() self.Label:SetTextColor(1, .82, 0, 1) end
        function slider:SetEnabled(on)
            self.sliderEnabled = on
            self.RightText:SetVertexColor(on and 1 or .5, on and .82 or .5, on and 0 or .5, 1)
            self.RightText:SetTextColor(on and 1 or .5, on and .82 or .5, on and 0 or .5, 1)
        end
        function slider:IsSliderEnabled() return self.sliderEnabled ~= false end
        local row = { Text = Gold(435), SliderWithSteppers = slider }
        function row:DisplayEnabled(on) self.Text:SetTextColor(on and 1 or .5, on and .82 or .5, on and 0 or .5, 1) end
        function row:GetRegions() return self.Text end
        local choice = { Text = Gold(445) }
        function choice:OnButtonStateChanged() self.Text:SetTextColor(1, .82, 0, 1) end
        local menuRow = { Text = Gold(455), Control = { Dropdown = choice } }
        local header = {Title = Text(465, env.GameFontHighlight), DefaultsButton = {Text = Gold(475)}}
        local section = {Title = Text(485, env.GameFontHighlight)}
        local binding = { Label = Gold(525), Button1 = {Text = Gold(535)}, Button2 = {Text = Gold(545)} }
        local controls = Box({row, menuRow, section, binding})
        local categories = { ScrollBox = Box({category}) }
        local panel = {GameTab = tab, CategoryList = categories, CloseButton = {Text = Gold(495)},
            Container = {SettingsList = {Header = header, ScrollBox = controls}}}
        local savedTitle, savedDisabled = palette.title, palette.disabled
        palette.title, palette.disabled = {.66, .22, .84, 1}, {.28, .3, .32, 1}
        skin.BlizzardYellow.TrackFrame(row)
        assert(skin.Checkmarks.TrackSettingsCategories(categories, "settings", panel))
        local function Covers(f, role, what)
            assert(f.color[1] == palette[role][1], "wrong Settings color for " .. what)
        end
        Covers(category.Label, "text", "inactive category")
        Covers(tab.Text, "text", "tab")
        Covers(row.Text, "text", "checkbox/slider caption")
        Covers(slider.RightText, "text", "slider readout")
        Covers(choice.Text, "text", "dropdown selection")
        Covers(header.Title, "title", "category title")
        Covers(section.Title, "title", "section title")
        Covers(header.DefaultsButton.Text, "text", "defaults")
        Covers(panel.CloseButton.Text, "text", "close")
        Covers(binding.Label, "text", "key binding")
        Covers(binding.Button1.Text, "text", "primary shortcut")
        Covers(binding.Button2.Text, "text", "secondary shortcut")
        category:UpdateStateInternal(false)
        choice:OnButtonStateChanged()
        row:DisplayEnabled(false)
        slider:SetEnabled(false)
        Covers(category.Label, "text", "category after hover")
        Covers(choice.Text, "text", "dropdown after hover")
        Covers(row.Text, "disabled", "disabled checkbox")
        Covers(slider.RightText, "disabled", "disabled readout")
        row:DisplayEnabled(true)
        slider:SetEnabled(true)
        local newRow = {Text = Gold(515)}
        controls.row(newRow)
        Covers(newRow.Text, "text", "recycled label")
        Fire(primary, "OnEnter")
        assert(Marker(405) and Marker(425) and Marker(435) and Marker(445) and Marker(515) and not Marker(465),
            "settings hover disagrees with primary color")
        Fire(primary, "OnLeave")
        local prev = palette.text
        palette.text = {.33, .61, .8, 1}
        skin.Registry.NotifyListeners("color", "text")
        skin.Registry.FlushStartupLayout()
        Covers(row.Text, "text", "live control")
        Covers(slider.RightText, "text", "live slider")
        Covers(choice.Text, "text", "live dropdown")
        palette.text[1] = palette.text[1] + 1 / 255
        skin.Registry.NotifyListeners("color", "text")
        skin.Registry.FlushStartupLayout()
        Covers(row.Text, "text", "one RGB step")
        assert(readout.vertex[3] == 1, "slider still multiplies the palette by native gold")
        skin.BlizzardYellow.TrackFrame(row)
        Covers(row.Text, "text", "rescan")
        choice.Text:SetTextColor(.43, .23, .95, 1)
        skin.Checkmarks.UntrackSettingsCategories(categories)
        assert(readout.vertex[2] == .82, "native slider vertex not restored")
        assert(choice.Text.color[1] == .43 and row.Text.color[2] == .82, "settings release overwrote a newer color or lost native gold")
        row:DisplayEnabled(true)
        assert(row.Text.color[2] == .82 and not controls.row, "released settings hooks still paint")
        palette.title, palette.disabled, palette.text = savedTitle, savedDisabled, prev
        env.EventRegistry, env.ButtonGroupBaseMixin, env.ScrollBoxListMixin = oldEvents, oldGroup, oldList
        env.hooksecurefunc = oldHook
    end
    palette.text, palette.blizzardYellow = text, yellow
    env.GameFontHighlight = oldFont
    swatch = Row("accentBright")
end
local open, panel = M.Widgets.OpenColorContextPicker
M.Widgets.OpenColorContextPicker = function(...) panel = open(...) return panel end
local function Targets()
    return { mod.adapter.HostColor("skin:color.accentBright"), mod.adapter.HostColor("skin:color.blue") }
end
assert(P.OpenRuleColors(swatch, "Colors", "skinning", {}, nil, Targets))
M.Widgets.OpenColorContextPicker = open
assert(panel and panel:IsShown())
assert(preview.colorSample.key == "accentBright" and preview.colorSample:IsShown())
panel:SetOwner(panel.owners[2])
Step()
assert(preview.colorSample.key == "blue", "selecting Interaction blue did not move focus")
assert(Marker(209) and Marker(209).tint:IsShown() and not Marker(106), "fill and edge confused")
local original = skin.DB.theme.colors.blue[1]
panel:Apply(.17, .45, .96)
Step()
assert(math.abs(preview.colorSample.r - .17) < .001 and Marker(209), "picker edit lost the live highlight")
skin.DB.theme.gradient = false
Step()
assert(not Marker(209), "an unused gradient stop is highlighted")
skin.DB.theme.gradient = true
panel:Finish(true)
assert(not driver:IsShown() and not preview.colorSample:IsShown() and not Marker(), "picker left stray highlights")
assert(math.abs(skin.DB.theme.colors.blue[1] - original) < .001, "cancel left an edited color")
assert(look == skin.DB.theme.look, "picker Cancel detached the look")
local count = #M.historyUndo
for _, entry in ipairs(skin.ColorOrder) do
    local button = create("Button", nil, env.UIParent)
    P.SkinColorFocus.Bind(button, skin, entry[1], entry[1])
    Fire(button, "OnEnter")
    assert(preview.colorSample:IsShown() and preview.colorSample.key == entry[1], "missing preview for " .. entry[1])
    Fire(button, "OnLeave")
    assert(not driver:IsShown() and not Marker())
    button:Hide()
end
assert(#M.historyUndo == count, "hovering over a palette wrote history")
Fire(swatch, "OnEnter")
MenuWorld.FireScript(driver, "OnEvent", "PLAYER_REGEN_DISABLED")
assert(not driver:IsShown() and not Marker() and not preview.colorSample:IsShown(), "combat left highlights active")
Fire(swatch, "OnEnter")
local epoch = P.Suite.Registry.profiles
P.Suite.Registry.profiles = {}
Step()
P.Suite.Registry.profiles = epoch
assert(not driver:IsShown() and not Marker(), "profile switch left highlights active")
skin.DB.theme.gradient, skin.DB.theme.gradientStrength = gradient, strength
assert(M.SyncExternalHistoryState())
methods.GetEffectiveScale = originalScale
env.CreateFrame = create
native:Hide()
-- The visible Colors page resets through the row store, including the ten
-- Micro Menu colors. Use the same targets as the context picker and compare
-- all four channels after cancel, class overrides, and the batched reset.
do
    local saved = P.CaptureHistoryState()
    local store, theme = P.SkinningStore, skin.Theme
    local factory = skin.Database.CreateFactoryProfile()
    local keys = {}
    local function Verify(key, expected, operation)
        local actual = { theme.GetColor(key) }
        for i = 1, 4 do
            assert(math.abs(actual[i] - expected[i]) < .0001, operation .. " " .. key .. " channel " .. i)
        end
    end
    local picked = { .218, .79, .53, .68 }
    local cr, cg, cb = theme.GetPlayerClassColor()
    P.SkinPageKit.batch = true
    for _, entry in ipairs(skin.ColorOrder) do
        local key = entry[1]
        local path = "skin:color." .. key
        keys[#keys + 1] = path
        local target = mod.adapter.HostColor(path)
        local before = target.captureState()
        target.set(unpack(picked))
        Verify(key, picked, "live")
        target.restoreState(before)
        Verify(key, before.color, "cancel")
        target.set(unpack(picked))
        assert(theme.SetClassColor(key, true))
        Verify(key, { cr, cg, cb, picked[4] }, "class")
        assert(theme.SetClassColor(key, false))
        Verify(key, picked, "class off")
    end
    P.SkinPageKit.batch = nil
    assert(store.Reset(keys))
    skin.Registry.FlushStartupLayout()
    for _, entry in ipairs(skin.ColorOrder) do
        local key = entry[1]
        Verify(key, factory.theme.colors[key], "page reset")
        assert(not store.Changed("skin:color." .. key) and not theme.IsClassColor(key), "stale " .. key)
    end
    assert(not skin.Registry.beforeColorFlush, "palette snapshot retained after reset")
    -- A named bar palette can differ from its saved Custom colors. Cancel
    -- must restore both, including the preset underneath a class override.
    local bar, key = skin.DB.icons.microMenu, "microIcon"
    assert(skin.MicroMenuSkin.ApplyPreset("modern"))
    local old = { theme.GetColor(key) }
    local target = mod.adapter.HostColor("skin:color." .. key)
    local underlying = skin.DB.theme.colors[key][1]
    local before = target.captureState()
    target.set(unpack(picked))
    target.restoreState(before)
    assert(skin.DB.theme.colors[key][1] == underlying, "cancel replaced the saved custom icon with the named tint")
    assert(theme.SetClassColor(key, true))
    before = target.captureState()
    target.set(unpack(picked))
    target.restoreState(before)
    assert(theme.SetClassColor(key, false))
    assert(bar.preset == "modern", "cancel discarded the preset underneath the class override")
    Verify(key, old, "named preset after cancel")
    -- Cancelling an unrelated color picker under Clean Modern keeps a waiting Micro Bar style; keeping the edit ends it.
    assert(theme.ApplyLook("cleanModern") and theme.SetClassColor(key, true))
    local other = mod.adapter.HostColor("skin:color.buttonBorder")
    before = other.captureState()
    other.set(.51, .61, .77, .9)
    other.restoreState(before)
    assert(theme.SetClassColor(key, false))
    assert(bar.preset == "modern", "cancelling an unrelated color picker lost the waiting Micro Bar style")
    assert(theme.SetClassColor(key, true))
    other.set(.51, .61, .77, .9)
    assert(theme.SetClassColor(key, false))
    assert(bar.preset == "custom", "keeping an unrelated color edit did not end the waiting Micro Bar style")
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
end
print("Skinning color highlights", #skin.ColorOrder)
