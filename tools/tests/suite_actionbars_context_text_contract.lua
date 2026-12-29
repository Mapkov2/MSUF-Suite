local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local c, NS = Support.CatalogDefaults(root, "actionbars", "ActionBars")
local E = NS.ActionBarEnum
local V = E.VISIBILITY
local function ResetConditions()
    for _, suffix in ipairs({ "Combat", "Mounted", "Target", "Focus", "Flying", "Group", "Casting", "Instance", "Skyriding", "Housing" }) do
        c["bar1Cond" .. suffix] = 1
    end
    c.bar1CondMouseover, c.bar1CondCombine, c.bar1Visibility = false, E.COMBINE.ANY, V.CUSTOM
end
ResetConditions()
c.bar1CondTarget, c.bar1CondFocus, c.bar1CondCombine = 4, 2, E.COMBINE.ALL
assert(NS.ActionBarConditionBody(c, 1) == "[@target,noharm] hide; [@focus,noexists] hide; show", "unit selectors leaked")
c.bar1UseGlobalVisibility, c.globalVisibility = true, V.COMBAT
assert(NS.ActionBarVisibilityMode(c, 1) == V.COMBAT, "global inheritance")
c.globalVisibility = V.OUT_OF_COMBAT
assert(NS.ActionBarVisibilityMode(c, 1) == V.OUT_OF_COMBAT, "global change did not propagate")
local detached = NS.ActionBarLocalVisibility(c, 1)
assert(detached.bar1Visibility == V.OUT_OF_COMBAT and detached.bar1UseGlobalVisibility == false,
    "direct bar edit did not begin with inherited values")
assert(c.bar1UseGlobalVisibility and c.globalVisibility == V.OUT_OF_COMBAT, "preparing a direct edit mutated saved rules")
c.bar1Visibility = V.NEVER
assert(NS.ActionBarVisibilityMode(c, 1) == V.NEVER, "global rules reenabled an off bar")
c.bar1UseGlobalVisibility = false
ResetConditions()
c.bar1CondCasting, c.bar1CondInstance = 2, 4
assert(NS.ActionBarConditionBody(c, 1) == "context", "external conditions entered a protected driver")
local state = { casting = false, instanceType = "party", inInstance = true }
assert(NS.ActionBarContextPasses(c, 1, state), "Any did not accept dungeon")
c.bar1CondCombine = E.COMBINE.ALL
assert(not NS.ActionBarContextPasses(c, 1, state), "All accepted a false cast condition")
state.casting = true
assert(NS.ActionBarContextPasses(c, 1, state), "All rejected both conditions")
c.bar1CondCasting, c.bar1CondInstance = 3, 9
state.casting, state.instanceType, state.inInstance = false, "none", false
assert(NS.ActionBarContextPasses(c, 1, state), "inverse contexts")

-- Real alpha owner and optional event subscriptions, with counted native calls.
ResetConditions()
local native, writes, events = 0, 0, {}
local casting, channeling, secret = false, false, {}
UnitCastingInfo = function()
    native = native + 1
    if casting then return rawequal(casting, secret) and secret or "Cast", nil, nil, nil, nil, false end
end
UnitChannelInfo = function()
    native = native + 1
    if channeling then return secret, nil, nil, nil, nil, false end
end
NS.IsCombatLocked = function() return false end
local S = { Public = function(value) return not rawequal(value, secret) end, editMode = false,
    Dispatch = function(fn, ...) return fn(...) end }
Support.IconSampling(root, S)
local AB = { ENUM = E, BAR_COUNT = NS.ActionBarCount, bars = {}, KEYS = {},
    Painter = { PaintBar = function() end }, M = { active = true, config = c,
        context = { Event = function(_, name, fn) events[name] = fn end,
            RemoveEvent = function(_, name) events[name] = nil end } } }
for i = 1, NS.ActionBarCount do
    local keys = {}
    for key in pairs(NS.SuiteCatalog.actionbars.rules) do
        local suffix = key:match("^bar" .. i .. "(.+)$")
        if suffix then keys[suffix] = key end
    end
    AB.KEYS[i] = keys
end
local attrs = { ["state-vis"] = "context" }
local stateReads = 0
local header = { GetAttribute = function(_, name)
        if name == "state-vis" then stateReads = stateReads + 1 end
        return attrs[name]
    end,
    SetAlpha = function(_, value) writes = writes + 1 end }
local bar = { index = 1, key = AB.KEYS[1], header = header, buttons = {} }
AB.bars[1] = bar
assert(loadfile(root .. "/MSUF_Suite_ActionBars/Visibility.lua"))("MSUF_Suite_ActionBars", { NS = NS, Suite = S, ActionBars = AB })
AB.SyncVisibilityContexts()
assert(native == 0 and next(events) == nil, "disabled context rules performed work")
c.bar1CondCasting = 2
AB.SyncVisibilityContexts()
assert(native == 2 and events.UNIT_SPELLCAST_START, "cast subscriptions missing")
AB.UpdateAlpha(bar)
assert(bar.alpha == .01 and bar.paintDormant, "false cast condition stayed painted")
casting = true
events.UNIT_SPELLCAST_START(nil, "UNIT_SPELLCAST_START", "player")
assert(bar.alpha == 1 and not bar.paintDormant, "cast start did not reveal")
casting = false
events.UNIT_SPELLCAST_STOP(nil, "UNIT_SPELLCAST_STOP", "player")
assert(bar.alpha == .01 and bar.paintDormant, "cast stop did not suspend paint")
local before = writes
events.UNIT_SPELLCAST_STOP(nil, "UNIT_SPELLCAST_STOP", "player")
assert(writes == before, "unchanged condition rewrote alpha")
casting = secret
events.UNIT_SPELLCAST_START(nil, "UNIT_SPELLCAST_START", "player")
assert(bar.alpha == 1, "secret cast name defeated the public event edge")
events.UNIT_SPELLCAST_FAILED(nil, "UNIT_SPELLCAST_FAILED", "player")
assert(bar.alpha == 1, "a failed second spell hid an active cast with a secret name")
casting, channeling = false, true
events.UNIT_SPELLCAST_CHANNEL_START(nil, "UNIT_SPELLCAST_CHANNEL_START", "player")
events.UNIT_SPELLCAST_FAILED(nil, "UNIT_SPELLCAST_FAILED", "player")
assert(bar.alpha == 1, "a failed second spell hid an active channel with a secret name")
channeling = false
events.UNIT_SPELLCAST_CHANNEL_STOP(nil, "UNIT_SPELLCAST_CHANNEL_STOP", "player")
assert(bar.paintDormant, "public cast-presence flag did not clear")
AB.StopVisibilityContexts()
assert(next(events) == nil, "context listeners leaked on stop")
ResetConditions()
c.bar1CondInstance = 4
local inInstance, kind = false, "none"
IsInInstance = function() return inInstance, kind end
AB.SyncVisibilityContexts()
AB.UpdateAlpha(bar)
assert(bar.paintDormant and events.ZONE_CHANGED_NEW_AREA, "instance context did not subscribe or fade")
inInstance, kind = true, "party"
events.ZONE_CHANGED_NEW_AREA()
assert(not bar.paintDormant, "entering dungeon did not reveal")
AB.StopVisibilityContexts()
-- Retained hover must follow context changes without another enter/leave.
ResetConditions()
c.bar1CondCasting, c.bar1CondCombine, c.bar1CondMouseover = 2, E.COMBINE.ALL, true
c.bar2UseGlobalVisibility, c.bar2Visibility, c.bar2FadeAlpha = false, V.MOUSEOVER, 20
local peerState, peerWrites = "fade", 0
local peerHeader = { GetAttribute = function() return peerState end,
    SetAlpha = function() peerWrites = peerWrites + 1 end }
local peer = { index = 2, key = AB.KEYS[2], header = peerHeader, buttons = {} }
AB.bars[2], bar.hover = peer, true
local function Cast(on)
    casting = on
    local event = on and "UNIT_SPELLCAST_START" or "UNIT_SPELLCAST_STOP"
    events[event](nil, event, "player")
end
AB.SyncVisibilityContexts()
AB.UpdateAllAlpha()
Cast(true)
assert(bar.alpha == 1 and peer.alpha == .2, "independent mouseover bar followed a cast")
Cast(false)
c.bar3UseGlobalVisibility, c.bar3Visibility, c.bar3FadeAlpha = false, V.MOUSEOVER, 20
local other = { index = 3, key = AB.KEYS[3], header = peerHeader, buttons = {} }
AB.bars[3], c.mouseoverShowAll = other, true
AB.UpdateAllAlpha()
stateReads = 0
Cast(true)
assert(bar.alpha == 1 and peer.alpha == 1 and other.alpha == 1, "shared mouseover missed cast start")
assert(stateReads == 2, "cast start rescanned the hovered bar for each peer")
local revealed = peerWrites
Cast(true)
assert(peerWrites == revealed, "unchanged shared hover rewrote peer alpha")
stateReads = 0
Cast(false)
assert(bar.alpha == .01 and peer.alpha == .2 and other.alpha == .2 and peerWrites == revealed + 2, "shared mouseover missed cast end")
assert(stateReads == 2, "cast end rescanned the hovered bar for each peer")

Cast(true)
peer.hover = true
Cast(false)
assert(bar.alpha == .01 and peer.alpha == 1 and other.alpha == 1, "cast end ignored another hovered bar")
AB.bars[3] = nil

-- An earlier context bar must see the later hovered bar's new eligibility.
c.bar2Visibility, c.bar2CondCasting, c.bar2CondCombat = V.CUSTOM, 2, 1
c.bar2CondCombine, c.bar2CondMouseover, c.bar1FadeAlpha = E.COMBINE.ALL, true, 20
peerState, bar.hover, peer.hover = "context", nil, true
AB.SyncVisibilityContexts()
AB.UpdateAllAlpha()
Cast(true)
assert(bar.alpha == 1 and peer.alpha == 1, "shared reveal depended on context bar order")
Cast(false)
assert(bar.alpha == .01 and peer.alpha == .01, "custom peers retained a finished cast")
AB.StopVisibilityContexts()
AB.bars[2] = nil
local forever, foreverNS = Support.CatalogDefaults(root, "actionbars", "ActionBars", { isForever = true })
assert(foreverNS.SuiteCatalog.actionbars.rules.bar1CondHousing.hidden
    and foreverNS.SuiteCatalog.actionbars.rules.bar1CondSkyriding.hidden, "unsupported Forever rules exposed")
forever.bar1CondCasting = 2
assert(foreverNS.ActionBarHasContext(forever, 1), "Forever cast contexts unavailable")

-- Mode selection leaves the ordinary tint as the direct default painter.
S.USABLE = { USABLE = 1, NO_POWER = 2, UNUSABLE = 3, OUT_OF_RANGE = 4 }
AB.styleGen = 1
AB.style = { kr = 1, kg = 1, kb = 1, rr = 1, rg = 0, rb = 0, tints = { [1] = { 1, 1, 1 } } }
AB.Painter.SetTint = function(fn) AB.Painter.Tint = fn end
assert(loadfile(root .. "/MSUF_Suite_ActionBars/RangeText.lua"))("MSUF_Suite_ActionBars", { NS = NS, Suite = S, ActionBars = AB })
AB.ConfigureRangeTint()
assert(AB.Painter.Tint == AB.TintIcon, "default mode added a dispatch wrapper")
local icon, text, textWrites = {}, {}, 0
function icon:SetVertexColor(r, g, b) self.r, self.g, self.b = r, g, b end
function text:SetTextColor(r, g, b) self.r, self.g, self.b = r, g, b; textWrites = textWrites + 1 end
local rec = { button = { icon = icon }, keyText = text, outOfRange = true }
AB.style.rangeKey, AB.style.rangeIcon = true, false
AB.ConfigureRangeTint()
AB.Painter.Tint(rec)
assert(icon.g == 1 and text.g == 0 and rec.outOfRange, "key-only range mode changed icon or lost range state")
local count = textWrites
AB.Painter.Tint(rec)
assert(textWrites == count, "unchanged text color rewrote the native font string")
rec.outOfRange = nil
AB.Painter.Tint(rec)
assert(text.g == 1, "range warning did not clear")
AB.style.rangeIcon, rec.outOfRange, rec.tint = true, true, nil
AB.Painter.Tint(rec)
assert(icon.g == 0 and text.g == 0, "combined range mode")

-- Four font overrides resolve once per style change, never per button.
S.catalog, S.USABLE_TINT = NS.SuiteCatalog, { [1] = { 1, 1, 1 }, [2] = { .5, .5, 1 }, [3] = { .4, .4, .4 } }
local resolves = 0
S.ResolveFont = function(key) resolves = resolves + 1; return key ~= "" and key .. ".ttf" or nil end
S.ClassRGB = function() return 1, 1, 1 end
S.RGB = function() return 1, 1, 1 end
UnitClass = function() return "Warrior", "WARRIOR" end
NS.HostBridge = { IconSkinLook = function() end }
NS.Safety = { CanAccessFrame = function(frame) return type(frame) == "table" end }
AB.ResolveShape = function(style) style.shape = "RECTANGLE" end
local function Noop() end
S.PlaceEdges = Noop
assert(loadfile(root .. "/MSUF_Suite_ActionBars/Style.lua"))("MSUF_Suite_ActionBars", { NS = NS, Suite = S, ActionBars = AB })
c.font, c.fontOutline = "Base", 2
AB.BuildStyle()
assert(resolves == 1 and AB.style.texts.keybind.font == "Base.ttf", "default fonts resolved extra paths")
c.keybindFontOverride, c.keybindFont, c.keybindFontOutline = true, "Keys", 3
c.cooldownFontOverride, c.cooldownFont, c.cooldownFontOutline = true, "Time", 1
AB.BuildStyle()
assert(AB.style.texts.keybind.font == "Keys.ttf" and AB.style.texts.keybind.flags == "", "key font override")
assert(AB.style.texts.cooldown.font == "Time.ttf" and AB.style.texts.cooldown.flags == "OUTLINE", "cooldown font override")
assert(AB.style.texts.macro.font == "Base.ttf" and AB.style.texts.macro.flags == "THICKOUTLINE", "other text types changed")
c.keybindFontOverride = false
AB.BuildStyle()
assert(AB.style.texts.keybind.font == "Base.ttf" and AB.style.texts.keybind.flags == "THICKOUTLINE", "font inheritance did not restore")

-- The normal styling path uses actual Context ownership for the native effect.
NS.Suite, NS.Public, NS.Dispatch = S, S.Public, S.Dispatch
NS.Safety = { IsForbidden = function() return false end }
NS.Skin, S.RestoreSaved = { Release = Noop }, Noop
MSUFSuite = NS
assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", {})
local context = S.NewContext("actionbars")
AB.M.context = context
local art = { ClearAllPoints = Noop, SetPoint = Noop, SetColorTexture = Noop, SetShown = Noop }
S.CreateTexture, S.CreateFontString = function() return art end, Noop
AB.DecorationHost = function(rec) return rec.button end
AB.HoverRing, AB.StyleDecoration, AB.RecolorGlow, AB.HookPress = Noop, Noop, Noop, Noop
local function CastButton(native)
    local fx = { scale = 1, alpha = .8, scaleWrites = 0 }
    function fx:GetScale() return self.scale end
    function fx:SetScale(value) self.scale, self.scaleWrites = value, self.scaleWrites + 1 end
    function fx:GetAlpha() return self.alpha end
    function fx:SetAlpha(value) self.alpha = value end
    local button = { SpellCastAnimFrame = fx, GetNormalTexture = Noop, GetHighlightTexture = Noop,
        GetPushedTexture = Noop, GetCheckedTexture = Noop }
    return { button = button, bar = bar, native = native, owned = true }, fx
end
local reused, reusedFx = CastButton(true)
local owned, ownedFx = CastButton(false)
bar.buttons, bar.styleGen, bar.size, bar.height = { reused, owned }, 1, 22, 22
AB.StyleAll()
assert(reusedFx.scale == 22 / 45 and ownedFx.scale == 22 / 45, "channel art kept Blizzard's full-size geometry")
bar.styleGen, bar.size, bar.height = 2, 40, 24
c.castAnimations = false
AB.StyleAll()
assert(reusedFx.scale == 24 / 45 and ownedFx.scale == 24 / 45, "the effect must fit the short side after resizing")
assert(reusedFx.alpha == 0 and ownedFx.alpha == 0, "disabled cast FX must be transparent on both kinds of buttons")
c.castAnimations = true
AB.StyleAll(true)
assert(reusedFx.alpha == .8 and ownedFx.alpha == .8 and reusedFx.scale == 24 / 45,
    "re-enabling must restore alpha without compounding the scale")
assert(reusedFx.scaleWrites == 2 and ownedFx.scaleWrites == 2, "the style pass rewrote unchanged scales")
context:Release()
assert(reusedFx.scale == 1 and ownedFx.scale == 1, "release must return the cast art to its native scale")
print("Action bars: global/context rules, isolated unit selectors, optional cast lifecycle and text range modes passed")
