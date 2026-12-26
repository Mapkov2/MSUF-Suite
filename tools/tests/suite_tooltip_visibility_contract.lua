local root = assert(arg[1], "repository root required")
local module, combat, instance = nil, false, false
local suite = {
    Install = function(_, value) module = value end,
    Public = function(value) return value ~= "secret" end,
    Finite = function(value) return type(value) == "number" and value == value end,
}
-- The client turns InCombatLockdown() on only after PLAYER_REGEN_DISABLED;
-- Suite.InCombat(event) answers for that event (MSUF_Suite/Core/Platform.lua).
local ns = {
    IsCombatLocked = function() return combat end,
    InCombat = function(event)
        if event == "PLAYER_REGEN_DISABLED" then return true end
        if event == "PLAYER_REGEN_ENABLED" then return false end
        return combat
    end,
    Safety = { IsForbidden = function() return false end,
        Field = function(target, key) if type(target) == "table" and target ~= "secret" then return target[key] end end,
        CanAccessFrame = function(frame) return type(frame) == "table" and not frame.denied end },
}
IsInInstance = function() return instance, instance and "party" or "none" end
Enum = { TooltipDataType = { Item = 1, Spell = 2, Unit = 3 } }
-- GameTooltip as addon code meets it: Hide() would run GameTooltip_OnHide in
-- the caller's context, so the helper must never call it.
local built, buildHooks, ownerReads = nil, 0, 0
suite.Dispatch = function(callback, ...) return callback(...) end
canaccesstable = function() return true end
TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(kind, callback)
    assert(kind == "ALL", "the visibility rules read one tooltip type only")
    built = callback
    buildHooks = buildHooks + 1
end }
assert(loadfile(root .. "/MSUF_Suite_Modules/TooltipLines.lua"))("MSUF_Suite_Modules", { NS = ns, Suite = suite })
local tooltip = { shown = false, alpha = 1, scripts = {}, hooks = {} }
function tooltip:IsShown() return self.shown end
function tooltip:GetOwner() ownerReads = ownerReads + 1; return self.owner end
function tooltip:GetAlpha() return self.alpha end
function tooltip:SetAlpha(value) self.alpha = value end
-- TooltipDataHandler.lua compares the type in the caller's context: a secret one (an aura while auras are
-- restricted, TooltipInfoDocumentation.lua SecretWhenUnitAuraRestricted) raises there.
function tooltip:IsTooltipType(kind)
    assert(self.tooltipType ~= "secret", "a secret tooltip type was compared")
    return self.tooltipType == kind
end
function tooltip:GetPrimaryTooltipData()
    if self.secretData then return "secret" end
    return self.tooltipType and { type = self.tooltipType } or nil
end
function tooltip:Show()
    if built then built(self, {}) end
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function tooltip:Hide() error("addon code ran GameTooltip_OnHide") end
function tooltip:NativeHide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
-- SetOwner and ClearLines clear the lines and run OnTooltipCleared; the tooltip
-- stays shown (GameTooltip.xml, SharedTooltipTemplates.xml).
function tooltip:Clear()
    self.tooltipType = nil
    if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
end
-- Plain SetText/AddLine content: no Blizzard data, so no TooltipData post-call;
-- Show() on a shown tooltip does not run OnShow again.
function tooltip:ShowPlain()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function tooltip:HookScript(name, callback)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end; callback(...) end
end
hooksecurefunc = function(owner, key, callback)
    assert(owner ~= GameTooltip, "shared tooltip method hook is forbidden")
    local original = owner[key]
    owner[key] = function(...) original(...); callback(...) end
end
GameTooltip = tooltip
-- The comparison tooltips are UIParent's children (GameTooltip.xml). The manager
-- owns them to the tooltip it compares, builds them, then shows and anchors them.
local function ComparisonTip(alpha)
    return { alpha = alpha, GetAlpha = tooltip.GetAlpha, SetAlpha = tooltip.SetAlpha,
        GetOwner = function(self) return self.owner end }
end
ShoppingTooltip1, ShoppingTooltip2 = ComparisonTip(.8), ComparisonTip(.7)
TooltipComparisonManager = { AnchorShoppingTooltips = function() end }
local function Compare(owner)
    for _, tip in ipairs({ ShoppingTooltip1, ShoppingTooltip2 }) do
        tip.owner = owner
        if built then built(tip, {}) end
    end
    TooltipComparisonManager:AnchorShoppingTooltips(true, true)
end
local function Comparisons(first, second)
    return ShoppingTooltip1.alpha == first and ShoppingTooltip2.alpha == second
end
-- The tooltip's scale belongs to the Suite core's owner (TooltipScale.lua).
ApproximatelyEqual = function(a, b) return math.abs(a - b) < .000001 end
ns.Finite = function(value) return type(value) == "number" and value == value end
assert(loadfile(root .. "/MSUF_Suite/Core/TooltipScale.lua"))("MSUF_Suite", ns)
local shift, held = false, {}
IsShiftKeyDown = function() return shift end
IsControlKeyDown = function() return held.ctrl or false end
IsAltKeyDown = function() return held.alt or false end
local context = { events = {} }
function context:Event(name, callback) self.events[name] = callback end
function context:RemoveEvent(name) self.events[name] = nil end
assert(loadfile(root .. "/MSUF_Suite_Tooltips/TooltipVisibility.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = ns, Suite = suite })
assert(module)
module.active, module.context = true, context
-- The choices of a kind (Core/Catalog/QualityOfLife.lua): Always, Out of combat, In combat with a key, With a key, Never.
local ALWAYS, OUT_OF_COMBAT, COMBAT_KEY, KEY, NEVER = 1, 2, 3, 4, 5
local function Choose(items, spells, units)
    module.config.showItems, module.config.showSpells, module.config.showUnits = items, spells or ALWAYS, units or ALWAYS
end
module.config = { inCombat = false, inInstances = false, scale = 100, revealModifier = 1 }
Choose(ALWAYS)
module:Enable()
for _ = 1, 20 do tooltip:Show() end
assert(buildHooks == 0 and ownerReads == 0, "scale-only tooltip registered visibility work")
tooltip:NativeHide()
-- A saved profile can still carry these legacy settings. Rebuilding in any
-- combination of world/instance and combat/normal uses the same rules.
module.config.inCombat, module.config.inInstances = true, true
module:Refresh()
assert(buildHooks == 0 and not next(context.events), "old profile installed combat or zone visibility work")
for _, inCombat in ipairs({ false, true }) do
    for _, inInstance in ipairs({ false, true }) do
        combat, instance = inCombat, inInstance
        tooltip.tooltipType = Enum.TooltipDataType.Item
        tooltip:Show()
        assert(tooltip.alpha == 1, "old visibility setting concealed a tooltip")
        tooltip:NativeHide()
    end
end
Choose(NEVER)
module:Refresh()
tooltip.tooltipType = Enum.TooltipDataType.Spell
tooltip:Show()
assert(tooltip.alpha == 1, "unselected tooltip type was concealed")
tooltip.tooltipType = Enum.TooltipDataType.Item
tooltip:Show()
assert(tooltip.alpha == 0, "item tooltip was not concealed")
tooltip.tooltipType = Enum.TooltipDataType.Spell
tooltip:Show()
assert(tooltip.alpha == 1, "the next tooltip of an unselected type stayed concealed")
tooltip.tooltipType = "secret"
tooltip:Show()
assert(tooltip.alpha == 1, "secret tooltip type was interpreted")
-- The same tooltip opened new, and with all of its data secret: OnShow judges it without a readable build.
for _, all in ipairs({ false, true }) do
    tooltip:NativeHide()
    tooltip.secretData = all
    tooltip:Show()
    assert(tooltip.alpha == 1, "a restricted aura tooltip was concealed")
end
tooltip.secretData = nil
Choose(ALWAYS, NEVER, NEVER)
module:Refresh()
tooltip.tooltipType = Enum.TooltipDataType.Spell
tooltip:Show()
assert(tooltip.alpha == 0, "spell tooltip was not concealed")
tooltip.tooltipType = Enum.TooltipDataType.Unit
tooltip:Show()
assert(tooltip.alpha == 0, "unit tooltip was not concealed")
tooltip:NativeHide()
-- DA-2: a concealed tooltip that the client reuses for plain text without a
-- Hide in between (SetOwner/ClearLines run OnTooltipCleared) must come back; a
-- rebuild from Blizzard data is judged again by the post-call.
Choose(NEVER)
module:Refresh()
tooltip.tooltipType = Enum.TooltipDataType.Item
tooltip:Show()
assert(tooltip.alpha == 0, "item tooltip was not concealed before the reuse")
tooltip:Clear()
tooltip:ShowPlain()
assert(tooltip.alpha == 1, "a concealed tooltip stayed invisible when reused for plain text")
tooltip.tooltipType = Enum.TooltipDataType.Item
tooltip:Show()
assert(tooltip.alpha == 0, "the rebuilt item tooltip was not concealed again")
tooltip:Clear()
tooltip.tooltipType = Enum.TooltipDataType.Spell
tooltip:Show()
assert(tooltip.alpha == 1, "a concealed tooltip stayed invisible when reused for an unselected type")
tooltip:Clear()
assert(tooltip.alpha == 1, "clearing an unconcealed tooltip changed its alpha")
tooltip:NativeHide()
for _, inCombat in ipairs({ false, true }) do
    for _, inInstance in ipairs({ false, true }) do
        combat, instance = inCombat, inInstance
        tooltip.tooltipType = Enum.TooltipDataType.Item
        tooltip:Show()
        assert(tooltip.alpha == 0, "filtered item visibility differed by combat or location")
        tooltip:Clear()
        tooltip.tooltipType = Enum.TooltipDataType.Spell
        tooltip:Show()
        assert(tooltip.alpha == 1, "unfiltered spell visibility differed by combat or location")
        tooltip:NativeHide()
    end
end
-- The comparison of a hidden item hides with it and comes back at its own alpha.
combat, instance = false, false
tooltip.tooltipType = Enum.TooltipDataType.Item
Compare(tooltip) -- the key was held or the setting is always on: built before the item shows
tooltip:Show()
assert(tooltip.alpha == 0 and Comparisons(0, 0), "a hidden item left its comparison on screen")
tooltip:NativeHide()
assert(Comparisons(.8, .7), "the comparison kept the hidden item's alpha")
Compare(tooltip)
assert(Comparisons(.8, .7), "a comparison without a hidden item lost its alpha")
tooltip:Show()
tooltip:Clear()
assert(Comparisons(.8, .7), "reused tooltip left the old comparison invisible")
tooltip.tooltipType = Enum.TooltipDataType.Item
tooltip:Show()
Compare(tooltip) -- the key was pressed while the item was up
assert(Comparisons(0, 0), "a comparison opened later showed beside a hidden item")
Choose(KEY)
module.config.revealModifier = 2
module:Refresh()
shift = true
context.events.MODIFIER_STATE_CHANGED()
assert(tooltip.alpha == 1 and Comparisons(.8, .7), "the reveal key did not show the comparison")
shift = false
context.events.MODIFIER_STATE_CHANGED()
assert(tooltip.alpha == 0 and Comparisons(0, 0), "the comparison stayed after the reveal key was released")
Choose(NEVER)
module:Refresh()
ShoppingTooltip1.alpha = .8
TooltipComparisonManager:AnchorShoppingTooltips(true, true)
assert(Comparisons(0, 0), "a comparison came back when the manager showed it again")
ShoppingTooltip1.alpha = .8
built(ShoppingTooltip1, {}) -- the socket window's current gem, without the manager
assert(Comparisons(0, 0), "a comparison built without the manager showed beside a hidden item")
Compare({})
assert(Comparisons(.8, .7) and tooltip.alpha == 0, "another tooltip's comparison was hidden with the item")
Compare(tooltip)
ShoppingTooltip1.alpha = .3 -- another addon's own fade
tooltip:NativeHide()
assert(Comparisons(.3, .7), "a comparison alpha set by someone else was overwritten")
ShoppingTooltip1.alpha, ShoppingTooltip2.alpha = 0, .7
Compare(tooltip)
tooltip:Show()
tooltip:NativeHide()
assert(Comparisons(0, .7), "a comparison hidden by someone else came back")
ShoppingTooltip1.alpha = .8
ShoppingTooltip1.denied = true
tooltip:Show()
assert(Comparisons(.8, 0), "a comparison the client denies was read or written")
ShoppingTooltip1.denied = nil
ShoppingTooltip2.owner = "secret"
module:Refresh()
assert(Comparisons(0, .7), "a secret owner was compared")
ShoppingTooltip2.owner = tooltip
module:Refresh()
module.active = false
module:Disable()
assert(tooltip.alpha == 1 and Comparisons(.8, .7), "disable left a comparison invisible")
Compare(tooltip)
tooltip:NativeHide()
module.active = true
Choose(ALWAYS, NEVER, NEVER)
module:Refresh()
tooltip:Show()
Compare(tooltip)
assert(tooltip.alpha == 1 and Comparisons(.8, .7), "spell or unit rules hid an item comparison")
tooltip:NativeHide()
tooltip.tooltipType = Enum.TooltipDataType.Spell
tooltip:Show()
Compare(tooltip)
assert(tooltip.alpha == 0 and Comparisons(.8, .7), "a hidden spell took a comparison with it")
tooltip:NativeHide()
Choose(NEVER, NEVER, NEVER)
module:Refresh()
-- The shared GameTooltip also renders MSUF unit/group frame tooltips.
-- Their own Always/OOC/Modifier/Never setting must win over every QoL rule.
tooltip._msufUnitTooltipOwner = {}
module.config.inCombat, module.config.inInstances = true, true
combat, instance = true, true
module:Refresh()
tooltip:Show()
assert(tooltip.alpha == 1, "QoL overrode MSUF unitframe tooltip visibility")
tooltip._msufUnitTooltipOwner = nil
tooltip:Show()
assert(tooltip.alpha == 0, "QoL did not resume after MSUF released the tooltip")
tooltip:NativeHide()
-- Clickable aura reminders use GameTooltip for their configured item/spell,
-- while ordinary native auras use the separate AuraButtonTooltip.
tooltip.owner = { _msufA3CastTooltip = true }
tooltip:Show()
assert(tooltip.alpha == 1, "QoL concealed an MSUF aura reminder with its own tooltip switch")
tooltip.owner = {}
tooltip:Show()
assert(tooltip.alpha == 0, "aura reminder exemption leaked to another owner")
tooltip:NativeHide()
tooltip.owner._msufA3CastTooltip = "secret"
tooltip:Show()
assert(tooltip.alpha == 0, "a restricted owner field exempted a foreign tooltip")
-- Turning off the last rule restores a tooltip already concealed by it.
tooltip.owner = nil
tooltip:Show()
assert(tooltip.alpha == 0)
module.config.inCombat, module.config.inInstances = false, false
Choose(ALWAYS)
module:Refresh()
assert(tooltip.alpha == 1 and next(context.events) == nil, "last rule left a tooltip or listener hidden")
local reads = ownerReads
for _ = 1, 20 do tooltip:Show() end
assert(ownerReads == reads and tooltip.alpha == 1, "registered callback repeated inactive visibility work")
Choose(ALWAYS, NEVER)
module:Refresh()
assert(buildHooks == 1 and tooltip.alpha == 0, "reenabling a rule lost or duplicated its rebuild handling")
module.active = false
module:Disable()
assert(tooltip.alpha == 1, "disable left the tooltip concealed")
tooltip:NativeHide()
tooltip:Show()
assert(tooltip.alpha == 1, "disabled module's permanent hook concealed the tooltip")

-- Every choice, kind and key: out of combat, both combat edges with the tooltip open, a first hover in combat, the
-- key pressed and released in combat. The client's combat lock starts after PLAYER_REGEN_DISABLED.
module.active = true
local KEYS = { function(down) held.alt = down end, function(down) shift = down end, function(down) held.ctrl = down end }
local function Fires(event)
    local callback = context.events[event]
    if callback then callback(module, event) end
end
local function CombatStarts() Fires("PLAYER_REGEN_DISABLED") combat = true end
local function CombatEnds() combat = false Fires("PLAYER_REGEN_ENABLED") end
-- choice -> shown: out of combat, in combat, in combat with the key held, out of combat with the key held
local SHOWN = {
    [ALWAYS] = { true, true, true, true }, [OUT_OF_COMBAT] = { true, false, false, true },
    [COMBAT_KEY] = { true, false, true, true }, [KEY] = { false, false, true, true }, [NEVER] = { false, false, false, false },
}
for kind, tooltipType in ipairs({ Enum.TooltipDataType.Item, Enum.TooltipDataType.Spell, Enum.TooltipDataType.Unit }) do
    for choice, shown in ipairs(SHOWN) do
        for modifier, Hold in ipairs(KEYS) do
            combat = false
            local picks = { ALWAYS, ALWAYS, ALWAYS }
            picks[kind], module.config.revealModifier = choice, modifier
            Choose(unpack(picks))
            module:Refresh()
            local watchesCombat = choice == OUT_OF_COMBAT or choice == COMBAT_KEY
            local function Expect(want, moment)
                assert((tooltip.alpha == 1) == want, ("kind %d, choice %d, key %d: wrong %s"):format(kind, choice, modifier, moment))
                local watched = choice == KEY or choice == COMBAT_KEY and combat
                assert((context.events.MODIFIER_STATE_CHANGED ~= nil) == (watched and tooltip.shown),
                    ("choice %d: the key watch is wrong %s"):format(choice, moment))
                assert((context.events.PLAYER_REGEN_DISABLED ~= nil) == watchesCombat
                    and (context.events.PLAYER_REGEN_ENABLED ~= nil) == watchesCombat,
                    ("choice %d: the combat events are wrong %s"):format(choice, moment))
            end
            local function Press(down) Hold(down) Fires("MODIFIER_STATE_CHANGED") end
            tooltip.tooltipType = tooltipType
            tooltip:Show()
            Expect(shown[1], "out of combat")
            Press(true)
            Expect(shown[4], "with the key held out of combat")
            Press(false)
            CombatStarts()
            Expect(shown[2], "when combat starts over an open tooltip")
            Press(true)
            Expect(shown[3], "with the key held in combat")
            tooltip:Show()
            Expect(shown[3], "when the client rebuilds the tooltip with the key held")
            Press(false)
            Expect(shown[2], "with the key released in combat")
            for other, HoldOther in ipairs(KEYS) do
                if other ~= modifier then
                    HoldOther(true)
                    Fires("MODIFIER_STATE_CHANGED")
                    Expect(shown[2], "with another key held")
                    HoldOther(false)
                end
            end
            tooltip:NativeHide()
            Expect(true, "after the tooltip closed in combat")
            tooltip:Show()
            Expect(shown[2], "on the first hover in combat")
            CombatEnds()
            Expect(shown[1], "when combat ends over an open tooltip")
            Press(true)
            CombatStarts()
            Expect(shown[3], "when combat starts with the key held")
            Press(false)
            -- A readable key is needed to show; a type the client keeps secret matches no kind.
            if modifier == 2 then
                Press("secret")
                Expect(shown[2], "with an unreadable key")
                Press(false)
            end
            tooltip:NativeHide()
            tooltip.tooltipType = "secret"
            tooltip:Show()
            assert(tooltip.alpha == 1, "a tooltip of a secret type was concealed in combat")
            tooltip:NativeHide()
            CombatEnds()
            Expect(true, "after combat without a tooltip")
        end
    end
end
Choose(COMBAT_KEY)
module:Refresh()
tooltip.tooltipType = Enum.TooltipDataType.Item
tooltip:Show()
CombatStarts()
assert(tooltip.alpha == 0)
module.active = false
module:Disable()
assert(tooltip.alpha == 1 and not next(context.events), "disable in combat left a hidden tooltip or a listener")
combat = false
tooltip:NativeHide()
tooltip:Show()

-- The dedicated native unit tooltip uses its own base scale and is still
-- governed by Core's unit-frame hover settings, including when Core loads later.
function tooltip:GetScale() return self.scale or 1 end
function tooltip:SetScale(scale) self.scale = scale end
local owned = setmetatable({ scripts = {}, alpha = 1, scale = .8 }, { __index = tooltip })
local native
ns.HostBridge = { UnitFrameNativeTooltip = function() return native end }
module.active = true
module.config.scale, module.config.showUnits = 125, NEVER
module:Enable()
native = owned
assert(context.events.ADDON_LOADED, "visibility did not wait for the late Core tooltip")(module, "ADDON_LOADED", "MidnightSimpleUnitFrames")
owned.tooltipType = Enum.TooltipDataType.Unit
owned:Show()
assert(ApproximatelyEqual(owned.scale, 1) and tooltip:GetScale() == 1.25, "native and shared base scales were mixed")
assert(owned.alpha == 1, "Suite visibility overrode Core on its dedicated unit tooltip")
owned:NativeHide()
assert(ApproximatelyEqual(owned.scale, .8) and tooltip:GetScale() == 1.25, "hiding the owned frame reset the shared scale")
owned:Show()
module.active = false
module:Disable()
assert(ApproximatelyEqual(owned.scale, .8) and tooltip:GetScale() == 1, "disable did not restore both base scales")
print("Suite tooltip visibility lifecycle passed")
