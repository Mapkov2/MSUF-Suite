local root = assert(arg[1])
local function NewWidget()
    local w = { visible = false }
    function w:Show() self.visible = true end
    function w:Hide() self.visible = false end
    function w:SetShown(value) self.visible = value end
    function w:IsShown() return self.visible end
    function w:SetCooldown(start, duration) self.timer = { start, duration } end
    function w:Clear() self.timer = nil end
    function w:SetText(value)
        assert(self.font, "SetText before the font was set (the client refuses it)")
        self.text = value
    end
    function w:Play() self.playing = true end
    function w:Stop() self.playing = false end
    function w:IsPlaying() return self.playing end
    w.CreateTexture, w.CreateFontString, w.CreateAnimationGroup, w.CreateAnimation = NewWidget, NewWidget, NewWidget, NewWidget
    return setmetatable(w, { __index = function(_, key)
        if key:sub(1, 3) == "Set" or key == "EnableMouse" or key == "ClearAllPoints" then return function() end end
    end })
end

local secret = {}
local stacks, restricted, sounds, soundChoice = 0, false, 0, nil
local function Public(value) return value ~= secret end
local function Finite(value) return type(value) == "number" and math.abs(value) < math.huge end
local function Once()
    return function() end
end
canaccesstable = function(value) return value ~= secret end
wipe = function(data) for key in pairs(data) do data[key] = nil end end
GetTime = function() return 50 end
SOUNDKIT = { RAID_WARNING = 1 }
PlaySound = function() sounds = sounds + 1 end
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function() return 3021 end }
C_Secrets = { ShouldSpellAuraBeSecret = function() return restricted end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    assert(not restricted and id == 99, "restricted aura or wrong override")
    return { applications = stacks, expirationTime = 60, duration = 10 }
end }
local module
local S = {
    CreateFrame = NewWidget, SetFont = function(fontString) fontString.font = true end, PlaceHost = Once(), RGB = function() return 1, .5, .3 end,
    Install = function(_, value) module = value end, Public = Public, Finite = Finite,
    PublicText = function(value) return Public(value) and type(value) == "string" and value or nil end,
    Text = function(value) return value end,
    QoLWarningSound = function(choice) sounds, soundChoice = sounds + 1, choice end,
}
dofile(root .. "/tools/tests/suite_test_support.lua").QoLSquareShapes(S)
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, S)
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/ProcAlerts.lua"))("QoL", { Suite = S, NS = {} })
local handlers = {}
module.context = {
    Event = function(_, event, callback) handlers[event] = callback end,
    RemoveEvent = function(_, event) handlers[event] = nil end,
}
module.config = { mode = 2, spells = "11", auraOverrides = "11:99", auraDetails = true,
    minimumStacks = 2, color = "ffffff", pulse = true, pulseSpeed = 440, sound = true, soundChoice = "kit:316401" }
local function Fire(event, value)
    local handler = handlers[event]
    if handler then handler(module, event, value) end
end
module:Enable()
assert(not handlers.UNIT_AURA, "no glow should leave the aura event dormant")
local show, hide = "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE"
Fire(show, secret)
Fire(show, 11)
assert(handlers.UNIT_AURA and module.shown == 0, "readable stacks below the threshold must be hidden")
stacks = 2
Fire("UNIT_AURA", "player")
assert(module.shown == 1 and sounds == 1 and soundChoice == "kit:316401", "the chosen sound plays")
assert(module.cues[1].cooldown.timer[2] == 10 and module.cues[1].stacks.text == 2)
Fire(show, 11)
assert(module.shown == 1 and sounds == 1, "duplicate native glow")
restricted = true
Fire("ADDON_RESTRICTION_STATE_CHANGED")
assert(module.shown == 1 and module.cues[1].cooldown.timer == nil,
    "a reliable glow remains, but the restricted aura timer is withdrawn")
Fire(hide, 11)
assert(module.shown == 0 and not handlers.UNIT_AURA)
-- Excluded glows in Selected spell IDs mode leave aura listeners dormant.
Fire(show, 22)
assert(module.shown == 0 and not handlers.UNIT_AURA and not handlers.ADDON_RESTRICTION_STATE_CHANGED,
    "a glow outside the spell list kept the aura listeners")
Fire(show, 11)
assert(handlers.UNIT_AURA and handlers.ADDON_RESTRICTION_STATE_CHANGED,
    "an eligible glow alongside an excluded one lost the aura listeners")
Fire(hide, 11)
assert(not handlers.UNIT_AURA and not handlers.ADDON_RESTRICTION_STATE_CHANGED,
    "hiding the eligible glow kept listeners for an excluded one")
module.config.mode = 1
module:Refresh()
assert(handlers.UNIT_AURA and module.shown == 1, "switching to All spell glows did not activate the aura listener")
module.config.mode = 2
module:Refresh()
assert(not handlers.UNIT_AURA and module.shown == 0, "returning to Selected spell IDs kept listeners for an excluded glow")
Fire(hide, 22)

Fire(show, 11)
S.editMode = true
module:Refresh()
assert(module.shown == 1 and module.cues[1].text.text == "Proc alert")
Fire(hide, 11)
assert(module.shown == 1, "native events cannot hide the edit sample")
S.editMode = false
module:Refresh()
assert(module.shown == 0)
assert(module.cues[1].text.visible and module.cues[1].background.visible, "Card is the default style")
module.config.style = 2
module:Refresh()
assert(not module.cues[1].text.visible and not module.cues[1].background.visible, "Icon style drops the text and card")
module.config.style = 3
module:Refresh()
assert(module.cues[1].text.visible, "Slim style keeps the name")
module.config.style = 6
module:Refresh()
assert(module.cues[1].text.visible and not module.cues[1].icon.visible and not module.cues[1].background.visible,
    "Text style shows only the name")
-- Text has no timer or stack label. Only a stack filter can need aura events.
restricted, stacks, module.config.minimumStacks = false, 1, 0
module:Refresh()
Fire(show, 11)
assert(module.shown == 1 and not handlers.UNIT_AURA and not handlers.ADDON_RESTRICTION_STATE_CHANGED,
    "text without a stack filter retained unused aura work")
Fire(hide, 11)
local name = C_Spell.GetSpellName
C_Spell.GetSpellName = function() return secret end
Fire(show, 11)
assert(handlers.UNIT_AURA and module.shown == 0, "missing spell name cannot recover")
C_Spell.GetSpellName = name
Fire("ADDON_RESTRICTION_STATE_CHANGED")
assert(module.shown == 1 and not handlers.UNIT_AURA, "resolved text metadata kept the retry listener")
module.config.minimumStacks = 2
module:Refresh()
assert(handlers.UNIT_AURA and module.shown == 0, "text stack filter lost its hidden proc")
stacks = 2
Fire("UNIT_AURA", "player")
assert(module.shown == 1, "stack threshold did not restore the text")
Fire(hide, 11)
module.config.style = 99
module:Refresh()
assert(module.style == 1, "an unknown style falls back to Card")
module.config.style = 3
local stage = NewWidget()
local sample = S.DrawProcAlertsPreview(stage, module.config)
local cues = stage.suiteProcAlertsPreview.cues
assert(sample.visible and #cues == 2 and cues[1].frame.visible and cues[2].stacks.text == 3, "menu sample")
assert(S.DrawProcAlertsPreview(stage, module.config) == sample, "the sample is built once")
module:Disable()
assert(not module.host.visible)
print("Proc alerts validated")
