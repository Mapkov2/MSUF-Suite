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
print("Skinning color highlights", #skin.ColorOrder)
