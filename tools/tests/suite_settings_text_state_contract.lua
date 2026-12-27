local root = assert(arg[1], "Suite root required")
local hooks, walks, reads = 0, 0, 0
local combat = false
local now = 1
GetTime = function() return now end
wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
local gold, gray = { 1, 0.82, 0, 1 }, { 0.5, 0.5, 0.5, 1 }
local white = { 1, 1, 1, 1 }
local disabled = { 0.3, 0.33, 0.37, 1 }
local desired = { 0.2, 0.7, 0.9, 1 }
local function Noop() end
InCombatLockdown = function() return combat end
securecallfunction = function(callback, ...) return callback(...) end
hooksecurefunc = function(target, method, callback)
    hooks = hooks + 1
    local original = assert(target[method])
    target[method] = function(...)
        local result = original(...)
        callback(...)
        return result
    end
end
local categoryChanged
EventRegistry = { RegisterCallback = function(_, _, callback) categoryChanged = callback end, UnregisterCallback = Noop }
ScrollBoxListMixin = { Event = { OnInitializedFrame = "init" } }
ButtonGroupBaseMixin = { Event = { Selected = "selected" } }

local NS = { Client = { hasSecrets = false }, Public = function() return true end,
    DB = { enabled = true }, IsCombatLocked = InCombatLockdown,
    Theme = { GetColor = function(role) return unpack(role == "disabled" and disabled or desired) end },
    AdapterKit = { textOwners = {} }, QuestText = { colors = {} },
    BlizzardFontNames = {},
    WindowActionSkin = { HasOwnedStates = Noop, GetExplicitKind = Noop, IsApplied = Noop, DisableOwner = Noop },
}
for _, path in ipairs({ "Safety", "Registry", "BlizzardYellow", "Checkmarks", "NativeMenuRows", "CheckmarksMenus" }) do
    assert(loadfile(root .. (path == "Safety" and "/MSUF_Suite/Appearance/" or "/MSUF_Suite_Skin/Core/") .. path .. ".lua"))("MSUF_Suite_Skin", NS)
end

local function Label()
    local label = { color = { unpack(gold) }, vertex = { unpack(white) } }
    function label:GetObjectType() return "FontString" end
    function label:GetTextColor() return unpack(self.color) end
    function label:SetTextColor(r, g, b, a)
        self.color[1], self.color[2], self.color[3], self.color[4] = r, g, b, a or 1
    end
    function label:GetVertexColor() return unpack(self.vertex) end
    function label:SetVertexColor(r, g, b, a)
        self.vertex[1], self.vertex[2], self.vertex[3], self.vertex[4] = r, g, b, a or 1
    end
    return label
end

local function Control(hasSlider)
    local row = { Text = Label() }
    function row:IsProtected() return self.protected == true, false end
    function row:GetRegions() reads = reads + 1 return self.Text end
    function row:DisplayEnabled(enabled) self.Text:SetTextColor(unpack(enabled and gold or gray)) end
    if hasSlider then
        local slider = { RightText = Label(), LeftText = Label(), IsProtected = row.IsProtected }
        function slider:GetRegions() reads = reads + 1 return self.LeftText, self.RightText end
        function slider:SetEnabled(enabled)
            local color = enabled and gold or gray
            self.LeftText:SetVertexColor(unpack(color))
            self.RightText:SetVertexColor(unpack(color))
        end
        row.SliderWithSteppers = slider
    end
    function row:EvaluateState(enabled)
        if self.SliderWithSteppers then self.SliderWithSteppers:SetEnabled(enabled) end
        self:DisplayEnabled(enabled)
    end
    return row
end

local function Same(a, b)
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end
local function Matches(label, color) return Same(label.color, color) end

local music, checkbox, independent = Control(true), Control(false), Control(true)
local slider = music.SliderWithSteppers
local function CheckSlider(text, vertex)
    for _, label in ipairs({ slider.LeftText, slider.RightText }) do
        assert(Matches(label, text), "unexpected slider text color")
        assert(Same(label.vertex, vertex), "native slider tint still multiplies the theme or was lost on release")
    end
end
local scroll = {
    RegisterCallback = function(self, _, callback, state) self.init, self.state = callback, state end,
    UnregisterCallback = function(self) self.init, self.state = nil, nil end,
    ForEachFrame = function(_, visit) walks = walks + 1 visit(music) end,
}
local categories = { ScrollBox = { RegisterCallback = Noop, UnregisterCallback = Noop, ForEachFrame = Noop } }
local panel = { GetSettingsList = function() return { ScrollBox = scroll } end }
local marks, yellow = NS.Checkmarks, NS.BlizzardYellow
assert(marks.TrackSettingsCategories(categories, "settings", panel))
scroll.init(scroll.state, checkbox)
do
    local probes = 0
    function slider:IsSliderEnabled() probes = probes + 1 end
    scroll.init(scroll.state, music)
    local afterInit = probes
    categoryChanged(scroll.state, {})
    assert(afterInit > 0 and probes == afterInit, "fresh settings row was painted twice in the same frame")
    scroll.init(scroll.state, music)
    afterInit = probes
    now = now + 1
    categoryChanged(scroll.state, {})
    assert(probes > afterInit, "a previous frame's settings row was skipped")
    slider.IsSliderEnabled = nil
end

-- Initial paint comes from GenericWindows. Master-volume changes re-evaluate
-- its dependent sliders and can also re-evaluate checkbox rows.
yellow.TrackFrame(music)
yellow.TrackFrame(slider)
yellow.TrackFrame(checkbox)
local initialWalks, initialReads = walks, reads
for _ = 1, 20 do
    music:EvaluateState(true)
    checkbox:EvaluateState(true)
    assert(Matches(music.Text, desired), "dependent slider name returned to Blizzard gold")
    CheckSlider(desired, white)
    assert(Matches(checkbox.Text, desired), "dependent checkbox name returned to Blizzard gold")
end
assert(walks == initialWalks and hooks == 3, "slider updates walked the list or installed more hooks")
assert(reads == initialReads, "an enabled-state update enumerated regions instead of using the named labels")

local before = reads
music:EvaluateState(false)
CheckSlider(disabled, white)
assert(Matches(music.Text, disabled) and Matches(slider.RightText, disabled) and reads == before,
    "disabled state should use its own theme color without visiting regions")
desired = { 0.8, 0.4, 0.6, 1 }
music:EvaluateState(true)
CheckSlider(desired, white)
assert(Matches(music.Text, desired) and Matches(slider.RightText, desired), "stale theme color after re-enable")
slider:SetEnabled(false)
CheckSlider(disabled, white)
assert(Matches(music.Text, desired) and Matches(slider.RightText, disabled),
    "disabling just the slider should retain the enabled row color")

combat, music.protected, slider.protected = true, true, true
music:EvaluateState(true)
CheckSlider(disabled, gold)
assert(Matches(music.Text, gold), "protected control repainted in combat")
combat, music.protected, slider.protected = false, false, false
independent:EvaluateState(true)
assert(Matches(independent.Text, gold), "untracked row was recolored")

assert(marks.UntrackSettingsCategories(categories))
music:EvaluateState(true)
assert(Matches(music.Text, gold) and Matches(slider.RightText, gold), "released row was recolored")
assert(marks.TrackSettingsCategories(categories, "settings", panel))
scroll.init(scroll.state, music)
music:EvaluateState(true)
assert(Matches(music.Text, desired) and Matches(slider.RightText, desired) and hooks == 3,
    "recycled control lost its tint or was hooked twice")
NS.DB.enabled = false
music:EvaluateState(true)
CheckSlider(desired, gold)
assert(Matches(music.Text, gold), "disabled skin repainted")
NS.DB.enabled = true
music:EvaluateState(true)
assert(yellow.Restore())
CheckSlider(gold, gold)
assert(Matches(music.Text, gold) and Matches(slider.RightText, gold), "global restore lost the native colors")
-- Blizzard places the scrollbar at the right edge of the category viewport,
-- with its lower anchor one UI unit to the left of that edge.
local rowRight, scrollbarLeft = 183, 182
local texture = { GetAtlas = function() return "Options_List_Active" end }
local row = { Texture = texture }
local paintedRight, selected, paints = nil, nil, 0
local fixed = {}
NS.Cosmetics = { Fade = Noop }
NS.ControlSkin = {}
function NS.ControlSkin.MarkFixedButtonSpec(spec, stable)
    assert(stable and not fixed[spec], "category material was not registered once")
    fixed[spec] = true
    return spec
end
function NS.ControlSkin.ApplyButton(button, _, spec)
    assert(button == row, "non-category frame was skinned as a category")
    paintedRight = rowRight - spec.inset
    assert(fixed[spec], "category paint cannot be reused")
    paints = paints + 1
    selected = spec.active
    return true
end
NS.Surface = { SetActive = function() error("category needed a second selection paint") end }
local categoryBox = {
    RegisterCallback = scroll.RegisterCallback,
    UnregisterCallback = scroll.UnregisterCallback,
    ForEachFrame = function(_, visit) visit(row) end,
}
local categoryList = { ScrollBox = categoryBox }
assert(marks.TrackSettingsCategories(categoryList, "settings-highlight", {}))
assert(selected and paintedRight < scrollbarLeft, "selected category edge meets the scrollbar")
paintedRight, selected = nil, nil
categoryBox.init(categoryBox.state, row)
assert(selected and paintedRight < scrollbarLeft, "recycled category edge meets the scrollbar")
texture.GetAtlas = function() return "Options_List_Hover" end
categoryBox.init(categoryBox.state, row)
assert(selected == false and paints == 3, "recycled category kept the old selection")
texture.GetAtlas = function() return "Options_List_Active" end
categoryBox.init(categoryBox.state, row)
assert(selected == true and paints == 4, "restored selection lost its active paint")

print("Suite Settings text state passed")
