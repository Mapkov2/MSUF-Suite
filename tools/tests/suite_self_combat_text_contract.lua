-- Exercise the real Suite context, synchronous combat text, secret sinks,
-- native animation lifetime, fixed pool, Edit Mode and state restoration.
local root = assert(arg[1], "repository root required")
local created, fontCount, reads, writes = 0, 0, 0, 0
-- Native calls the paint path may skip: animation Stop, frame SetAlpha, Dispatch.
local stops, alphas, dispatches = 0, 0, 0
-- Font writes the paint path must not make: SetFontHeight and S.SetFont.
local fontHeights, fontSets = 0, 0
local duringEvent, vehicle, validEvent, locked = false, false, true, false
local activeUnit, cvar, spellAlerts = "target", "1", false
local secret = setmetatable({}, {
    __tostring = function() error("secret stringified in Lua") end,
    __concat = function() error("secret concatenated") end,
    __add = function() error("secret arithmetic") end,
    __lt = function() error("secret compared") end,
    __le = function() error("secret compared") end,
})
local healSecret = setmetatable({}, getmetatable(secret))
local firstPayload, secondPayload = secret, healSecret
local secretZero = setmetatable({}, getmetatable(secret))
local nativeZero, nativeDamage = {}, {}
if arg[2] ~= "fallback" then
    C_StringUtil = {
        TruncateWhenZero = function(value)
            assert(rawequal(value, secret) or rawequal(value, secretZero), "unexpected native absorb formatting input")
            return rawequal(value, secretZero) and nativeZero or nativeDamage
        end,
        WrapString = function(value, prefix, suffix)
            assert(prefix == "-" and suffix == "", "native formatter must own the damage sign")
            return value == nativeZero and "" or "-12"
        end,
    }
end
local Widget
Widget = function()
    local w = { scripts = {}, events = {}, shown = false }
    function w:SetScript(event, fn)
        assert(event ~= "OnUpdate", "combat text must not install OnUpdate")
        self.scripts[event] = fn
    end
    function w:RegisterEvent(event)
        assert(event ~= "COMBAT_LOG_EVENT_UNFILTERED")
        self.events[event] = true
    end
    function w:RegisterUnitEvent(event, unit) assert(unit == "player"); self.events[event] = true end
    function w:UnregisterEvent(event) self.events[event] = nil end
    function w:UnregisterAllEvents() for event in pairs(self.events) do self.events[event] = nil end end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:ClearAllPoints() end
    function w:SetPoint(point, parent, relative, x, y) self.point, self.x, self.y = point, x, y end
    function w:SetFrameStrata() end
    function w:EnableMouse(value) assert(value == false) end
    function w:SetAllPoints() end
    function w:SetJustifyH() end
    function w:SetJustifyV() end
    function w:SetWordWrap() end
    function w:SetFontHeight(size) self.fontSize = size; fontHeights = fontHeights + 1 end
    function w:SetTextColor(r, g, b) self.r, self.g, self.b = r, g, b end
    -- A C sink may receive a secret without any Lua coercion.
    function w:SetFormattedText(format, value) self.format, self.value = format, value end
    function w:SetAlpha(value) self.alpha = value; alphas = alphas + 1 end
    function w:IsShown() return self.shown end
    function w:SetShown(value) self.shown = value end
    function w:IsForbidden() return false end
    function w:IsProtected() return false end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:CreateAnimationGroup()
        local animation = Widget()
        function animation:SetLooping(value) assert(value == "NONE") end
        function animation:Stop() self.playing = false; stops = stops + 1 end
        function animation:Play() self.playing = true end
        function animation:CreateAnimation(kind)
            assert(kind == "Translation" or kind == "Alpha")
            local part = {}
            function part:SetOrder(order) assert(order == 1) end
            function part:SetOffset(x, y) self.x, self.y = x, y end
            function part:SetDuration(duration) self.duration = duration end
            function part:SetStartDelay(delay) self.delay = delay end
            function part:SetFromAlpha(value) self.from = value end
            function part:SetToAlpha(value) self.to = value end
            return part
        end
        return animation
    end
    return w
end
UIParent = Widget()
CombatText = Widget()
CombatText:Show()
UnitName = function() return "Tester" end
GetRealmName = function() return "Realm" end
UnitHasVehicleUI = function(unit) assert(unit == "player"); return vehicle end
local blocked
C_Secrets = { ShouldUnitIdentityBeSecret = function(unit) return unit == blocked end }
C_CombatText = {
    GetActiveUnit = function() return activeUnit end,
    SetActiveUnit = function(unit) activeUnit = unit end,
    GetCurrentEventInfo = function()
        assert(duringEvent, "synchronous payload was read after its event")
        reads = reads + 1
        return firstPayload, secondPayload
    end,
}
C_CVar = {
    GetCVarBool = function(key)
        assert(key == "floatingCombatTextReactives_v2" and duringEvent)
        return spellAlerts
    end,
    GetCVar = function(key) assert(key == "enableFloatingCombatText"); return cvar end,
    SetCVar = function(key, value)
        assert(key == "enableFloatingCombatText")
        cvar, writes = value, writes + 1
    end,
}
local function Dispatch(callback, ...) dispatches = dispatches + 1; return callback(...) end
local NS = {
    Public = function(value)
        return not rawequal(value, secret) and not rawequal(value, healSecret) and not rawequal(value, secretZero)
    end,
    Client = { SupportsEvent = function() return validEvent end },
    IsCombatLocked = function() return locked end,
    Safety = { IsForbidden = function() return false end },
    Skin = { Release = function() end }, RootDB = {}, Dispatch = Dispatch,
}
local mover
local S = { instances = {}, Dispatch = Dispatch, editMode = false }
S.RegisterOwnedMover = function(id, element, options)
    assert(id == "selfCombatText" and element == "text")
    mover = options
end
NS.Suite = S
_G.MSUFSuite = NS
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/QualityOfLifeCombatText.lua"))("MSUF_Suite", NS)
S.catalog = NS.SuiteCatalog
local spec = assert(S.catalog.selfCombatText)
assert(spec.defaultEnabled == false and spec.optIn and spec.rules.enabled.default == false)
assert(spec.available() == true and spec.cvars.enableFloatingCombatText)
local get = C_CombatText.GetCurrentEventInfo
C_CombatText.GetCurrentEventInfo = nil
assert(spec.available() == false, "absent APIs must disable the feature")
C_CombatText.GetCurrentEventInfo = get
validEvent = false
assert(spec.available() == false)
validEvent = true
S.CreateFrame = function() created = created + 1; return Widget() end
S.CreateFontString = function() fontCount = fontCount + 1; return Widget() end
S.SetFont = function(text, _, size) text.fontSize = size; fontSets = fontSets + 1 end
S.RGB = function(hex) return tonumber(hex:sub(1, 2), 16)/255, tonumber(hex:sub(3, 4), 16)/255, tonumber(hex:sub(5, 6), 16)/255 end
S.Queue = function() error("combat text must not defer its payload") end
local private = {}
assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", private)
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/CombatText/SelfCombatText.lua"))("MSUF_Suite_QualityOfLife", private)
local M = assert(S.instances.selfCombatText)
assert(created == 0 and fontCount == 0 and reads == 0 and writes == 0, "disabled module did work")
M.config = {}
for key, rule in pairs(spec.rules) do M.config[key] = rule.default end
M.context, M.active = S.NewContext("selfCombatText"), true
M:Enable()
M:RegisterMovers()
assert(mover.getFrame() == M.host and mover.xKey == "x" and mover.yKey == "y")
-- COMBAT_TEXT_UPDATE lives on the context's direct frame (Runtime.lua).
local function Holder(event)
    local direct = M.context.directFrame
    if direct and direct.events[event] then return direct end
    return M.context.frame
end
local function Event(event, ...)
    local frame = Holder(event)
    assert(frame.events[event], event .. " is not registered")
    duringEvent = event == "COMBAT_TEXT_UPDATE"
    frame.scripts.OnEvent(frame, event, ...)
    duringEvent = false
end
-- Host, 20 slots, the routing frame and the direct frame (COMBAT_TEXT_UPDATE);
-- two strings per slot, one per size.
assert(created == 23 and fontCount == 40 and #M.slots == 20)
assert(cvar == "0" and activeUnit == "player" and not CombatText.shown)
assert(not M.context.frame.events.ADDON_LOADED, "loaded native UI left an addon listener")
local frames, fonts = created, fontCount
locked = true
Event("COMBAT_TEXT_UPDATE", "DAMAGE")
local text = M.slots[1].text
assert(rawequal(text.value, secret) and text.format == "-%s" and M.slots[1].animation.playing)
Event("COMBAT_TEXT_UPDATE", "HEAL_CRIT")
text = M.slots[2].text
assert(rawequal(text.value, healSecret) and text.format == "+%s" and text.fontSize == M.critSize)
assert(M.slots[2].fade.delay + M.slots[2].fade.duration == M.config.duration)
Event("COMBAT_TEXT_UPDATE", "SPELL_BLOCK")
assert(rawequal(M.slots[3].text.value, secret) and M.slots[3].text.format == "-%s")
-- Shared/CombatText.lua uses the second payload (arg3) to distinguish
-- partial damage from a full block/resist notice. The first field can
-- still contain an amount on a full notice.
local position = M.cursor
firstPayload, secondPayload = 37, nil
for _, kind in ipairs({ "BLOCK", "SPELL_BLOCK", "RESIST", "SPELL_RESIST" }) do
    Event("COMBAT_TEXT_UPDATE", kind)
    assert(M.cursor == position, "full " .. kind .. " made a damage number")
end
firstPayload, secondPayload = secret, healSecret
Event("COMBAT_TEXT_UPDATE", "RESIST")
assert(rawequal(M.slots[M.cursor].text.value, secret) and M.slots[M.cursor].text.format == "-%s",
    "partial mitigation did not send its secret damage directly to the native sink")
for _, kind in ipairs({ "ABSORB", "SPELL_ABSORB" }) do
    local before = M.cursor
    firstPayload, secondPayload = 0, 37
    Event("COMBAT_TEXT_UPDATE", kind)
    assert(M.cursor == before, "a full absorb made a -0 damage number")
    firstPayload, secondPayload = 12, nil
    Event("COMBAT_TEXT_UPDATE", kind)
    assert(M.cursor == before, "an absorb notice without partial damage showed a number")
    secondPayload = 37
    Event("COMBAT_TEXT_UPDATE", kind)
    assert(M.cursor ~= before and M.slots[M.cursor].text.format == "-%s"
        and M.slots[M.cursor].text.value == 12, "a partial absorb lost its damage")
end
if C_StringUtil then
    firstPayload = secretZero
    Event("COMBAT_TEXT_UPDATE", "ABSORB")
    assert(M.slots[M.cursor].text.format == "%s" and M.slots[M.cursor].text.value == "",
        "a secret zero must not leave a damage sign")
    firstPayload = secret
    Event("COMBAT_TEXT_UPDATE", "SPELL_ABSORB")
    assert(M.slots[M.cursor].text.format == "%s" and M.slots[M.cursor].text.value == "-12",
        "positive secret damage must keep its sign")
else
    firstPayload = secret
    Event("COMBAT_TEXT_UPDATE", "SPELL_ABSORB")
    assert(M.slots[M.cursor].text.format == "-%s" and rawequal(M.slots[M.cursor].text.value, secret),
        "absorb should keep forwarding a secret when native formatters are unavailable")
end
firstPayload = 0
Event("COMBAT_TEXT_UPDATE", "BLOCK")
assert(M.slots[M.cursor].text.value == 0, "the absorb guard changed BLOCK handling")
firstPayload = secret
local before = reads
M.config.showHealing = false
Event("COMBAT_TEXT_UPDATE", "PERIODIC_HEAL")
Event("COMBAT_TEXT_UPDATE", "SPELL_AURA_START")
assert(reads == before, "unselected or unrelated events read the payload")
M.config.showHealing = true
M.config.maxMessages = 3
for i = 1, 100 do Event("COMBAT_TEXT_UPDATE", "SPELL_DAMAGE_CRIT") end
assert(created == frames and fontCount == fonts and M.cursor <= 3, "burst grew the pool")
local slot = M.slots[M.cursor]
slot.animation.scripts.OnFinished(slot.animation)
assert(not slot.frame.shown, "finished animation left text visible")
-- The 2026-10-07 raid trace: 1,061 COMBAT_TEXT_UPDATE in 60 s (CombatText
-- 9.6 ms self), 417 paints (6.6 ms self). Each event came through a
-- Dispatch; each paint stopped the slot's animation and reset the frame's
-- alpha. Now: no Dispatch, a Stop only for a slot whose message still
-- moves, no SetAlpha (the fade is an animation; the frame's alpha stays 1).
do
    M.config.maxMessages = 20
    for i = 1, 20 do Event("COMBAT_TEXT_UPDATE", "SPELL_DAMAGE") end
    for i = 1, 20 do
        local each = M.slots[i]
        if each.animation.playing then each.animation.scripts.OnFinished(each.animation) end
    end
    stops, alphas, dispatches = 0, 0, 0
    for i = 1, 20 do Event("COMBAT_TEXT_UPDATE", "SPELL_DAMAGE") end
    assert(stops == 0 and alphas == 0 and dispatches == 0, ("finished slots cost %d Stop, %d SetAlpha and %d Dispatch")
        :format(stops, alphas, dispatches))
    for i = 1, 20 do assert(M.slots[i].animation.playing and M.slots[i].frame.shown, "a reused slot did not play") end
    for i = 1, 20 do Event("COMBAT_TEXT_UPDATE", "SPELL_DAMAGE") end
    assert(stops == 20, "a slot whose message still moves was not restarted")
    for i = 1, 20 do assert(M.slots[i].frame.alpha ~= 0, "a slot frame kept a zero alpha") end
    Event("COMBAT_TEXT_UPDATE", "SPELL_AURA_START")
    assert(dispatches == 0, "an unpainted message type went through Dispatch")
    M.config.maxMessages = 3
end
-- The 2026-10-11 raid trace: 827 paints (Paint 9.95 ms self) on reused
-- slots, crit and normal in turn; each change of size was a SetFontHeight.
-- A slot now has a string per size, sized once per Layout: the messages show
-- on the string of their size, in their colour, and no paint writes a font.
do
    M.config.maxMessages = 20
    local MESSAGES = { "SPELL_DAMAGE", "SPELL_DAMAGE_CRIT", "HEAL", "HEAL_CRIT" }
    local last = {}
    fontHeights, fontSets = 0, 0
    for round = 1, 3 do
        for i = 1, 20 do
            local message = MESSAGES[(i + round) % 4 + 1]
            Event("COMBAT_TEXT_UPDATE", message)
            last[M.cursor] = message
        end
    end
    assert(fontHeights == 0 and fontSets == 0, ("alternating sizes wrote %d font heights and %d fonts")
        :format(fontHeights, fontSets))
    for i = 1, 20 do
        local each, message = M.slots[i], last[i]
        local crit, heal = message:find("CRIT") ~= nil, message:find("HEAL") ~= nil
        local shown, hidden = each.crit, each.normal
        if not crit then shown, hidden = each.normal, each.crit end
        assert(each.text == shown and shown.shown and not hidden.shown, "slot " .. i .. " showed the wrong string")
        assert(each.normal.fontSize == M.config.fontSize and each.crit.fontSize == M.critSize
            and M.critSize == M.config.fontSize * M.config.critScale / 100, "a slot string lost its size")
        assert(shown.format == (heal and "+%s" or "-%s"), "slot " .. i .. " shows the wrong sign")
        local r = heal and M.healR or M.damageR
        assert(shown.r == r and shown.g == (heal and M.healG or M.damageG)
            and shown.b == (heal and M.healB or M.damageB), "slot " .. i .. " shows the wrong colour")
    end
    M.config.maxMessages = 3
end
-- Spell Alerts are an independent Blizzard option. Changing it mid-combat
-- must affect the very next event, even with both number categories off.
do
    M.config.showDamage, M.config.showHealing = false, false
    local cursor, count = M.cursor, reads
    firstPayload, secondPayload = "Execute", nil
    Event("COMBAT_TEXT_UPDATE", "SPELL_ACTIVE")
    assert(M.cursor == cursor and reads == count, "disabled spell alert consumed a slot or payload")
    spellAlerts = true
    Event("COMBAT_TEXT_UPDATE", "SPELL_ACTIVE")
    assert(reads == count + 1 and M.cursor ~= cursor, "enabled spell alert was dropped")
    local alert = M.slots[M.cursor]
    assert(alert.animation.playing and alert.text == alert.crit and alert.text.value == "Execute")
    assert(alert.text.format == "<%s>" and alert.text.r == 1 and alert.text.g == .82 and alert.text.b == 0)
    firstPayload = nil
    Event("COMBAT_TEXT_UPDATE", "SPELL_ACTIVE")
    assert(M.slots[M.cursor] == alert, "missing spell name consumed a slot")
    firstPayload = secret
    Event("COMBAT_TEXT_UPDATE", "SPELL_ACTIVE")
    assert(rawequal(M.slots[M.cursor].text.value, secret), "secret spell name must reach the native sink")
    M.config.showDamage, M.config.showHealing = true, true
    for i = 1, M.config.maxMessages do Event("COMBAT_TEXT_UPDATE", "SPELL_DAMAGE_CRIT") end
    assert(alert.text.format == "-%s" and alert.text.g == M.damageG, "next crit kept the spell alert style")
    spellAlerts = false
    count = reads
    Event("COMBAT_TEXT_UPDATE", "SPELL_ACTIVE")
    assert(reads == count, "spell alerts remained enabled")
    secondPayload = healSecret
end
vehicle = true
Event("UNIT_ENTERED_VEHICLE", "player")
assert(activeUnit == "vehicle")
Event("UNIT_EXITING_VEHICLE", "player")
vehicle = false
assert(activeUnit == "player")
locked = false
S.editMode = true
M:Refresh()
before = reads
Event("COMBAT_TEXT_UPDATE", "DAMAGE")
assert(reads == before and M.preview and M.slots[1].frame.shown and not M.slots[1].animation.playing)
M:HideEditPreview()
assert(not M.preview and not M.slots[1].frame.shown)
S.editMode = false
M.config.direction = 2
M:Refresh()
assert(M.slots[1].move.y == -M.config.distance)
-- The direct registered callback isolates allocations from this test's mocks.
local callback = M.context.callbacks.COMBAT_TEXT_UPDATE
duringEvent = true
collectgarbage("collect")
collectgarbage("stop")
local memory = collectgarbage("count")
for i = 1, 10000 do callback(M, "COMBAT_TEXT_UPDATE", "DAMAGE") end
local allocated = collectgarbage("count") - memory
collectgarbage("restart")
duringEvent = false
assert(allocated < 1, "combat-text burst allocated " .. allocated .. " KB")
M.active = false
M:Disable()
M.context:Release()
assert(cvar == "1" and activeUnit == "target" and not next(M.context.frame.events) and CombatText.shown
    and not next(M.context.directFrame.events), "release kept combat text events")
before = reads
duringEvent = true
callback(M, "COMBAT_TEXT_UPDATE", "DAMAGE")
duringEvent = false
assert(reads == before, "disabled callback did work")
assert(not M.host.shown and not M.slots[1].animation.playing)
-- Reactivation reuses the pool; another addon/user's later changes survive.
M.active = true
M:Enable()
assert(created == frames and fontCount == fonts)
cvar, activeUnit = "1", "focus"
before = writes
M.active = false
M:Disable()
M.context:Release()
assert(cvar == "1" and activeUnit == "focus" and writes == before)
CombatText = nil
M.active = true
M:Enable()
assert(M.context.frame.events.ADDON_LOADED, "missing native UI was not watched")
Event("ADDON_LOADED", "Unrelated")
assert(M.context.frame.events.ADDON_LOADED)
CombatText = Widget()
CombatText:Show()
Event("ADDON_LOADED", "Blizzard_CombatText")
assert(not CombatText.shown and not M.context.frame.events.ADDON_LOADED)
M.active = false
M:Disable()
M.context:Release()
assert(CombatText.shown and not next(M.context.frame.events))
activeUnit, M.active = "target", true
M:Enable()
blocked, M.active = "target", false
M:Disable()
M.context:Release()
assert(activeUnit == "player", "a restricted unit was restored")
activeUnit, M.active, blocked = "focus", true, "player"
M:Enable()
assert(activeUnit == "focus", "a restricted unit was selected")
M.active = false
M:Disable()
M.context:Release()
print("suite self combat text: secret-safe synchronous events, fixed allocation-free pool, native lifetime and restore passed")
