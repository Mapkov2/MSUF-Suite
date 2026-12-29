local root = assert(arg[1], "Suite root required")

-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; the caller goes on.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end

local faded = {}
local textureReads = 0
local function Region(path)
    local region = { path = path, alpha = 1, shown = false }
    function region:GetTexture()
        textureReads = textureReads + 1
        return self.path
    end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(alpha)
        self.alpha = alpha
        if alpha == 0 then faded[self] = true end
    end
    function region:IsShown() return self.shown end
    function region:GetDrawLayer() return self.layer or "BACKGROUND" end
    return region
end

local visible, active, specs, surfaces = {}, {}, {}, {}
local attaches = {}
local eventFrame
CreateFrame = function()
    local events = {}
    function events:RegisterEvent(event) self.event = event end
    function events:UnregisterEvent(event)
        if self.event == event then self.event = nil end
    end
    function events:SetScript(script, callback)
        if script == "OnEvent" then self.onEvent = callback end
    end
    eventFrame = eventFrame or events
    return events
end
hooksecurefunc = function(target, method, callback)
    local native = target[method]
    target[method] = function(self, ...)
        native(self, ...)
        callback(self, ...)
    end
end
local windowMode, geometryOwners = "extended", {}
local palette = { text = { .8, .9, 1, 1 }, muted = { .5, .6, .7, 1 }, title = { .9, .8, .7, 1 }, disabled = { .3, .3, .3, 1 } }
local refreshColors, flushRoot
local function Label()
    local label = { color = { 1, 1, 1, 1 } }
    function label:GetObjectType() return "FontString" end
    function label:GetTextColor() return unpack(self.color) end
    function label:SetTextColor(...) self.color = { ... } end
    return label
end
local locked, deferred = false, {}
local secretTitle = "restricted macro caption"
issecretvalue = function(value) return rawequal(value, secretTitle) end
local platform = dofile(root .. "/tools/fixtures/core_public_values.lua")
local NS = {
    SuiteCore = function() return platform end,
    DB = { enabled = true },
    QuestText = { colors = {} },
    ControlSkin = {
        ApplySearchBox = function(input, owner, spec) specs[input] = spec return true end,
        ApplyButton = function(button, owner, spec) specs[button] = spec return true end,
    },
    IsCombatLocked = function() return locked end,
    -- Holds the jobs of a fight until the contract drains them.
    CombatGate = { RunOrDefer = function(key, callback) deferred[key] = callback return false, "combat" end },
    Cosmetics = {
        Fade = function(region) if region then faded[region] = true; region:SetAlpha(0) end end,
        FadeNineSlice = function(region) if region then faded[region] = true end end,
    },
    Surface = {
        -- One surface record per target, like Registry's.
        Attach = function(button, spec)
            attaches[button] = (attaches[button] or 0) + 1
            visible[button] = true
            specs[button] = spec
            local surface = surfaces[button]
            if not surface then
                surface = { edge = { SetDrawLayer = function(self, layer, sublevel)
                    self.layer, self.sublevel = layer, sublevel
                end } }
                surfaces[button] = surface
            end
            surface.spec, surface.visible = spec, true
            return surface
        end,
        SetActive = function(button, selected) active[button] = selected end,
        SetVisible = function(button, shown)
            visible[button] = shown
            if surfaces[button] then surfaces[button].visible = shown end
        end,
    },
    Client = { HasAddOn = function() return true end },
    Registry = { GetSurface = function(target) return surfaces[target] end, AddListener = function() end,
        RegisterRootFlush = function(callback) flushRoot = callback end,
        WatchSettings = function(job) refreshColors = job end },
    PublicAPI = {},
    Theme = { GetWindowAnimationMode = function() return windowMode end, GetColor = function(key) return unpack(palette[key]) end },
    Motion = { WindowEnabled = function() return windowMode ~= "off" end, Enabled = function() return true end },
    WindowMotion = {
        Watch = function(target, owner) geometryOwners[target] = owner return true end,
        Unwatch = function(target, owner)
            if geometryOwners[target] == owner then geometryOwners[target] = nil end
        end,
    },
}
-- The real guards and ScrollBox row helpers.
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterKit.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterTextColors.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/BlizzardYellow.lua"))("MSUF_Suite_Skin", NS)
assert(type(flushRoot) == "function", "yellow text did not register its closed-window replay")
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/SharedChrome.lua"))("MSUF_Suite_Skin", NS)
local MacroWindow = assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/MacroWindow.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/ContentMotion.lua"))("MSUF_Suite_Skin", NS)

local function Button(selected)
    local button = {
        Icon = Region(), SelectedTexture = Region(), Highlight = Region(),
        backdrop = Region("Interface\\Buttons\\UI-EmptySlot-Disabled"),
        ownFill = Region(), hooks = {}, Name = Label(),
    }
    button.SelectedTexture.shown = selected
    function button:GetRegions() return self.backdrop, self.ownFill end
    function button:HookScript(name, callback) self.hooks[name] = callback end
    return button
end

local one, two = Button(false), Button(false)
two.backdrop.path = 136509
function two.backdrop:GetTexCoord()
    local low, high = 0.140625, 0.84375
    return low, low, low, high, high, low, high, high
end
local rows = { one, two }
local scrollBox = {}
scrollBox.viewReady = false
function scrollBox:HasView() return self.viewReady end
function scrollBox:ForEachFrame(callback)
    assert(self.viewReady, "ForEachFrame reached an uninitialized Blizzard view")
    for _, button in ipairs(rows) do callback(button) end
end
function scrollBox:RegisterCallback(event, callback, owner)
    self.event, self.callback, self.owner = event, callback, owner
end
function scrollBox:UnregisterCallback(event, owner)
    assert(event == self.event and owner == self.owner)
    self.callback, self.owner = nil, nil
end
ScrollBoxListMixin = { Event = { OnInitializedFrame = "initialized" } }
MacroFramePortrait = Region()
MacroFrameSelectedMacroBackground = Region()
MacroHorizontalBarLeft = Region()
MacroFrameTextBackground = { NineSlice = Region() }
MacroFrameText, MacroFrameEnterMacroText, MacroFrameCharLimitText, MacroFrameSelectedMacroName = Label(), Label(), Label(), Label()
MacroFrameSelectedMacroName:SetTextColor(.2, .4, .6, 1)
NS.BlizzardYellow.directStates[MacroFrameSelectedMacroName] = { original = { 1, .82, 0, 1 }, applied = { .2, .4, .6, 1 } }
MacroSaveButton = {}
CREATE_MACROS = "Create Macros"
local heading = Label()
local titleReads = 0
function heading:GetText()
    titleReads = titleReads + 1
    return CREATE_MACROS
end
local input = Label()
input.IconSelectorPopupNameLeft = Region()
MacroPopupFrame = { BorderBox = { IconSelectorEditBox = input, IconSelectionText = Label(), EditBoxHeaderText = Label() } }
local picker, icon, hint = { RegisterCallback = scrollBox.RegisterCallback, UnregisterCallback = scrollBox.UnregisterCallback }, Button(true), Label()
GameFontDisableSmall, GameFontHighlightSmall = {}, {}
function hint:SetFontObject(font) self:SetTextColor(1, 1, 1, 1) end
MacroPopupFrame.IconSelector = { ScrollBox = picker }
MacroPopupFrame.BorderBox.TopEdge = Region()
MacroPopupFrame.BorderBox.SelectedIconArea = { SelectedIconText = { SelectedIconDescription = hint }, SelectedIconButton = Button(false) }
local frame = {
    Bg = Region(), NineSlice = Region(),
    MacroSelector = nil,
    SelectedMacroButton = Button(false),
    divider = Region("Interface\\ClassTrainerFrame\\UI-ClassTrainer-HorizontalBar"),
    dividerRight = Region(),
    PortraitContainer = Region(),
    Inset = { Bg = Region(), NineSlice = Region() },
    shown = false,
    hooks = {},
}
frame.PortraitContainer.portrait = Region()
function frame.dividerRight:GetPoint()
    return "LEFT", MacroHorizontalBarLeft, "RIGHT"
end
function frame:IsShown() return self.shown end
function frame:IsVisible() return self.shown end
function frame:GetAlpha() return 1 end
function frame:Update() self.nativeUpdated = true end
function frame:SelectMacro(index) self.MacroSelector:UpdateAllSelectedTextures(index) end
function frame:GetRegions() return self.divider, self.dividerRight, heading end
function frame:HookScript(script, callback)
    local previous = self.hooks[script]
    self.hooks[script] = function(...)
        if previous then previous(...) end
        callback(...)
    end
end
function frame:CreateAnimationGroup()
    local group = { plays = 0 }
    function group:CreateAnimation(kind)
        assert(kind == "Alpha")
        local animation = {}
        for _, key in ipairs({ "Duration", "Smoothing", "FromAlpha", "ToAlpha" }) do
            animation["Set" .. key] = function(self, value) self[key] = value end
        end
        return animation
    end
    function group:SetScript() end
    function group:Play() self.plays, self.playing = self.plays + 1, true end
    function group:IsPlaying() return self.playing end
    function group:Stop() self.playing = false end
    return group
end
assert(MacroWindow.Start("blizzardWindows") and eventFrame.event == "ADDON_LOADED",
    "Macro window did not wait for Blizzard_MacroUI")
MacroFrame = frame
eventFrame.onEvent(eventFrame, "ADDON_LOADED", "Other_Addon")
assert(not faded[MacroFramePortrait] and eventFrame.event == "ADDON_LOADED",
    "Unrelated addon load styled the Macro window")
eventFrame.onEvent(eventFrame, "ADDON_LOADED", "Blizzard_MacroUI")
assert(not faded[MacroFramePortrait] and frame.hooks.OnShow and not eventFrame.event,
    "Macro window touched Blizzard's hidden, unfinished selector")
assert(NS.ContentMotion.IsWindow(frame) and geometryOwners[frame],
    "MacroFrame did not register its window motion before the first Blizzard show")
frame.MacroSelector = { ScrollBox = scrollBox }
function frame.MacroSelector:UpdateAllSelectedTextures(index)
    for i, button in ipairs(rows) do button.SelectedTexture.shown = index == i end
end
frame.shown = true
frame.hooks.OnShow(frame)
local opening = NS.ContentMotion.records[frame]
assert(opening and opening.alpha.Duration == 0.24 and opening.group.plays == 1,
    "first Macro opening did not use exactly one Extended window fade")
frame.shown = false
frame.hooks.OnHide(frame)
windowMode, frame.shown = "off", true
frame.hooks.OnShow(frame)
assert(opening.group.plays == 1 and not opening.group.playing,
    "MacroFrame still used menu motion with window animations off")
windowMode = "extended"
assert(faded[MacroFramePortrait] and scrollBox.callback and not faded[one.backdrop],
    "Macro window did not wait for the selector view")
scrollBox.viewReady = true
local frameAttaches = attaches[frame]
frame:Update()
-- SetAccountMacros and SetCharacterMacros both call SelectMacro *after* Update.
frame:SelectMacro(1)
assert(active[one] and not active[two], "opening the macro tab required a click to paint the selection")
assert(frame.nativeUpdated and faded[one.backdrop] and faded[two.backdrop],
    "Macro skin did not follow Blizzard's native Update")
-- Opening runs OnShow and Update twice: the window chrome takes one pass.
frame.hooks.OnShow(frame)
frame:Update()
assert(attaches[frame] == frameAttaches and MacroFramePortrait.alpha == 0,
    "Blizzard's Update and OnShow repeated the Macro window chrome pass")
-- Recycled slots only follow the selection once styled.
local slotAttaches, reads = attaches[one], textureReads
active[one] = nil
scrollBox.callback(scrollBox.owner, one)
scrollBox.callback(scrollBox.owner, two)
assert(faded[one.backdrop] and faded[two.backdrop],
    "Initialized macro rows kept the native slot background")
assert(attaches[one] == slotAttaches and textureReads == reads and active[one] == true,
    "a recycled Macro slot was styled again instead of following its selection")
-- A slot whose surface another skin replaced takes the slot surface again.
NS.Surface.Attach(one, { role = "card" })
scrollBox.callback(scrollBox.owner, one)
assert(specs[one] and specs[one].role == "button",
    "a Macro slot kept a surface another skin attached")
-- Update runs inside Blizzard's call: a raising slot is reported and
-- Blizzard's Update goes on.
local raising = Button(false)
function raising:GetRegions() error("contract: macro slot raised") end
rows[#rows + 1] = raising
local before = #reported
local updated = pcall(frame.Update, frame)
table.remove(rows)
assert(updated and #reported == before + 1,
    "a raising Macro slot escaped into Blizzard's Update")
assert(MacroWindow.Apply(frame, "blizzardWindows"))
assert(not faded[one.ownFill], "A second pass faded the Suite slot surface")
assert(faded[MacroFramePortrait] and faded[MacroFrameSelectedMacroBackground]
    and faded[frame.PortraitContainer] and faded[frame.PortraitContainer.portrait]
    and faded[frame.Inset.Bg] and faded[frame.Inset.NineSlice]
    and faded[MacroHorizontalBarLeft]
    and faded[frame.divider] and faded[frame.dividerRight] and faded[one.backdrop]
    and faded[MacroFrameTextBackground.NineSlice],
    "Macro window kept its native portrait, divider, slot or editor chrome")
assert(specs[frame] and specs[frame].role == "popup"
    and specs[frame].fillAlphaScale > 1,
    "Macro adapter did not own a dense dark window shell")
assert(active[one] == true and active[two] == false and scrollBox.callback,
    "Macro selection or pooled-row styling was not initialized")

frame:SelectMacro(2)
assert(active[one] == false and active[two] == true,
    "Macro selection did not follow Blizzard's click result")
locked = true
frame:SelectMacro(1)
assert(active[one] == false and active[two] == true, "a Macro slot was painted in combat")
locked = false
assert(deferred["macro-window:selection"], "a macro picked in combat queued no selection pass")
deferred["macro-window:selection"]()
assert(active[one] == true and active[two] == false, "the macro picked in combat was not marked after it")
-- Scrolling in combat hands the slots to other macros, or needs a new slot.
deferred["macro-window:selection"], locked = nil, true
one.SelectedTexture.shown = false
local fresh = Button(true)
rows[#rows + 1] = fresh
scrollBox.callback(scrollBox.owner, one)
scrollBox.callback(scrollBox.owner, fresh)
assert(active[one] == true and active[fresh] == nil and not faded[fresh.backdrop], "a scrolled Macro slot was painted in combat")
locked = false
assert(deferred["macro-window:selection"], "scrolling the macro list in combat queued no pass for its slots")
deferred["macro-window:selection"]()
assert(active[one] == false and active[fresh] == true, "scrolling in combat left the selection mark on another macro")
assert(faded[fresh.backdrop] and visible[fresh], "a macro slot created in combat kept Blizzard's slot art after it")
assert(attaches[frame] == 2, "the pass after combat repeated the Macro window chrome")
table.remove(rows)
frame:SelectMacro(1)
frame:SelectMacro(2)
local three = Button(false)
rows[#rows + 1] = three
scrollBox.callback(scrollBox.owner, three)
assert(faded[three.backdrop] and visible[three] and active[three] == false,
    "a newly recycled Macro button kept Blizzard slot art")
assert(MacroFrameText.color[1] == .8 and MacroFrameEnterMacroText.color[1] == .8
    and MacroFrameCharLimitText.color[1] == .5 and MacroFrameSelectedMacroName.color[1] == .9
    and heading.color[1] == .9 and one.Name.color[1] == .8 and three.Name.color[1] == .8, "macro labels did not take their theme roles")
assert(specs[frame.MacroSelector].role == "card" and specs[MacroFrameTextBackground].role == "input"
    and specs[one].inset < 0, "macro grid and editor are not distinct from slot edges")
assert(specs[MacroSaveButton] and specs[MacroSaveButton].role == "buttonPrimary" and specs[input] and specs[input].role == "input"
    and input.IconSelectorPopupNameLeft.alpha == 0 and input.color[1] == .8
    and MacroPopupFrame.BorderBox.IconSelectionText.color[1] == .8, "macro dialog kept its legacy input or text")
picker.callback(picker.owner, icon)
local iconReads = textureReads
picker.callback(picker.owner, icon)
assert(icon.backdrop.alpha == 0 and icon.SelectedTexture.alpha == 1 and icon.Icon.alpha == 1
    and textureReads == iconReads and MacroPopupFrame.BorderBox.TopEdge.alpha == 0, "picker lost icon feedback or rescanned the row")
hint:SetFontObject(GameFontDisableSmall)
assert(hint.color[1] == .3, "missing icon lost its disabled color")
hint:SetFontObject(GameFontHighlightSmall)
assert(hint.color[1] == .8, "available icon lost the active hint color")
palette.text[1] = .42
refreshColors()
assert(MacroFrameText.color[1] == .42 and three.Name.color[1] == .42, "theme change missed macro text")
three.Name:SetTextColor(.12, .23, .34, 1)
NS.BlizzardYellow.Restore()
assert(MacroWindow.Disable("blizzardWindows") and not scrollBox.callback
    and visible[one] == false and visible[three] == false
    and visible[frame] == false
    and visible[frame.Inset] == false and visible[MacroFrameTextBackground] == false,
    "Macro window did not release its visual ownership")
assert(not NS.ContentMotion.IsWindow(frame) and not geometryOwners[frame] and not opening.group.playing,
    "Macro window did not release its animation ownership")
assert(MacroFramePortrait.alpha == 1 and frame.Bg.alpha == 1
    and frame.NineSlice.alpha == 1 and one.backdrop.alpha == 1
    and frame.Inset.NineSlice.alpha == 1,
    "Macro window did not restore exact native alpha values")
assert(MacroFrameText.color[1] == 1 and one.Name.color[1] == 1 and three.Name.color[1] == .12
    and visible[frame.MacroSelector] == false, "macro disable lost native colors or kept the grid")
assert(MacroFrameSelectedMacroName.color[2] == .82 and input.color[1] == 1
    and input.IconSelectorPopupNameLeft.alpha == 1, "disable retained an intermediate tint or popup skin")
assert(not picker.callback and icon.backdrop.alpha == 1 and MacroPopupFrame.BorderBox.TopEdge.alpha == 1, "picker art was not released")

-- The window pass conceals the same art first. Releasing both gives Blizzard's alpha back.
local shared = Region()
shared.shown = true
function shared:GetObjectType() return "Texture" end
function shared:SetVertexColor() end
function shared:Show() self.shown = true end
function shared:Hide() self.shown = false end
function shared:SetShown(value) self.shown = value end
frame.Bg = shared
for _ = 1, 2 do
    assert(NS.Cosmetics.FadeDecoration(shared, "blizzardWindows") and MacroWindow.Apply(frame, "blizzardWindows"))
    assert(shared.alpha == 0 and not shared.shown, "the window background stayed visible under the skin")
    assert(MacroWindow.Disable("blizzardWindows"))
    NS.Cosmetics.RestoreOwner("blizzardWindows")
    assert(shared.alpha == 1 and shared.shown, "the Macro window kept no background after its skin was released")
end

local reads, caption = titleReads, CREATE_MACROS
for _, invalid in ipairs({ "", secretTitle }) do
    CREATE_MACROS = invalid
    assert(MacroWindow.Apply(frame, "blizzardWindows"))
    assert(titleReads == reads, "an empty or restricted caption scanned anonymous macro labels")
    assert(MacroWindow.Disable("blizzardWindows"))
end
CREATE_MACROS = caption

print("Macro window: native actions preserved, pooled slots, selection and disable passed")
