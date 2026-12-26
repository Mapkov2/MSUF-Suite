local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }

-- Conceals Blizzard's main tooltip by alpha. GameTooltip:Hide() from addon
-- code would run GameTooltip_OnHide in the addon's context and leave the
-- fields it writes (waitingForData, infoList and others, GameTooltip.lua)
-- tainted for later builds. A concealed tooltip keeps working natively at
-- alpha 0 and gets its alpha back when it hides, when a later Show() no longer
-- matches a rule, or when it is cleared for new content (a reused tooltip
-- need not hide in between). The comparison tooltips of a concealed item go
-- with it: they are UIParent's children and do not inherit its alpha. The held
-- key shows a tooltip whose choice asks for it. The same OnShow hook sets the
-- tooltip's scale percent with NS.TooltipScale, which composes it with
-- Blizzard's own scale and any Minimap hover scale; OnHide gives it back.
local M = {}
local TYPE_CHOICES = {
    { "showItems", "Item" },
    { "showSpells", "Spell" },
    { "showUnits", "Unit" },
}
-- The five choices of a kind (Core/Catalog/QualityOfLife.lua TOOLTIP_SHOWN).
local ALWAYS, OUT_OF_COMBAT, COMBAT_KEY, KEY, NEVER = 1, 2, 3, 4, 5
local SCALE_SOURCE = "tooltipVisibility"
-- revealModifier choice -> the key to hold.
local REVEAL_KEYS = { IsAltKeyDown, IsShiftKeyDown, IsControlKeyDown }
-- The original alpha can be opaque. It is not a flag for ownership.
local concealed, concealedAlpha
-- Comparison tooltip -> its own alpha while it is concealed with GameTooltip.
local comparisonAlpha = {}
local watching, combatWatched, rulesEnabled = false, false, false
local buildHooked, itemIconHooked, nativeUnitTooltip
local Apply

local function Exempt(tooltip)
    -- GameTooltip is shared. MSUF's own unit/group visibility mode owns it
    -- until MSUF clears this marker on hide (also when another owner reuses it).
    if tooltip._msufUnitTooltipOwner ~= nil then return true end
    -- Clickable aura reminders show their item or spell here and have their
    -- own tooltip switch.
    local owner = tooltip:GetOwner()
    local reminder = NS.Safety.Field(owner, "_msufA3CastTooltip")
    if S.Public(reminder) and reminder == true then return true end
    return false
end

-- What the choice of the tooltip's kind means now: ALWAYS, KEY or NEVER. A type the client keeps secret has no kind.
local function ChoiceNow(tooltip, event)
    if Exempt(tooltip) then return ALWAYS end
    local c = M.config
    for i = 1, #TYPE_CHOICES do
        local kind = TYPE_CHOICES[i]
        local choice = c[kind[1]]
        if choice ~= ALWAYS and S.TooltipLines.IsType(tooltip, kind[2]) then
            if choice ~= OUT_OF_COMBAT and choice ~= COMBAT_KEY then return choice end
            if not NS.InCombat(event) then return ALWAYS end
            return choice == COMBAT_KEY and KEY or NEVER
        end
    end
    return ALWAYS
end

local function SyncComparison(tip, hidden)
    if not NS.Safety.CanAccessFrame(tip) then return end
    local alpha, owner = tip:GetAlpha(), tip:GetOwner()
    if not S.Finite(alpha) then return end
    if hidden and S.Public(owner) and owner == GameTooltip then
        if alpha ~= 0 then
            comparisonAlpha[tip] = alpha
            tip:SetAlpha(0)
        end
    elseif comparisonAlpha[tip] then
        if alpha == 0 then tip:SetAlpha(comparisonAlpha[tip]) end
        comparisonAlpha[tip] = nil
    end
end

local function SyncComparisons()
    if not concealed and next(comparisonAlpha) == nil then return end
    local hidden = concealed and S.TooltipLines.IsType(GameTooltip, "Item")
    SyncComparison(ShoppingTooltip1, hidden)
    SyncComparison(ShoppingTooltip2, hidden)
    return hidden
end

-- A foreign fade can make the same tooltip visible without another build.
local function StillConcealed(tooltip)
    if tooltip ~= GameTooltip or not NS.Safety.CanAccessFrame(tooltip) then return false end
    local alpha = tooltip:GetAlpha()
    if S.Public(alpha) and alpha == 0 then return true end
    P.skipCursorFollow = nil
    return false
end

local function Reveal(tooltip)
    if not concealed then return end
    local alpha = tooltip:GetAlpha()
    if S.Public(alpha) and alpha == 0 then tooltip:SetAlpha(concealedAlpha) end
    concealed, concealedAlpha, P.skipCursorFollow = false, nil, nil
    SyncComparisons()
end

-- The key is watched only while a tooltip on screen asks for it.
local function WatchReveal(wanted)
    if wanted == watching then return end
    watching = wanted
    if wanted then
        M.context:Event("MODIFIER_STATE_CHANGED", Apply, IN_COMBAT)
    else
        M.context:RemoveEvent("MODIFIER_STATE_CHANGED")
    end
end

-- Combat edges matter only to a tooltip that is open while they pass.
local function WatchCombat(wanted)
    if wanted == combatWatched then return end
    combatWatched = wanted
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        if wanted then M.context:Event(event, Apply, IN_COMBAT) else M.context:RemoveEvent(event) end
    end
end

local function RevealHeld()
    local held = REVEAL_KEYS[M.config.revealModifier]()
    return S.Public(held) and held == true
end

Apply = function(_, event)
    local tooltip = GameTooltip
    if not M.active or not rulesEnabled or not tooltip:IsShown() then return end
    local choice = ChoiceNow(tooltip, event)
    WatchReveal(choice == KEY)
    if choice == NEVER or choice == KEY and not RevealHeld() then
        if not concealed then concealedAlpha, concealed = tooltip:GetAlpha(), true end
        tooltip:SetAlpha(0)
        local item = SyncComparisons()
        P.skipCursorFollow = item and choice == NEVER and S.Finite(concealedAlpha) and concealedAlpha > 0 and StillConcealed or nil
    else
        Reveal(tooltip)
    end
end

-- The scale is relative to Blizzard's own, which comes back with ReleaseScale
-- (the default percent changes nothing).
local function ApplyScale(tooltip)
    NS.TooltipScale.Set(SCALE_SOURCE, M.config.scale, tooltip)
end

local function ReleaseScale(tooltip)
    NS.TooltipScale.Set(SCALE_SOURCE, nil, tooltip)
end

local function ScaleOwnedUnitTooltip(tooltip)
    if M.active then ApplyScale(tooltip) end
end

function P.PrepareTooltipScale(frame)
    if M.active and (frame == GameTooltip or frame == nativeUnitTooltip) then ApplyScale(frame) end
end

local function BindOwnedUnitTooltip()
    local host = NS.HostBridge
    if not nativeUnitTooltip and host and host.UnitFrameNativeTooltip then
        nativeUnitTooltip = host.UnitFrameNativeTooltip()
        if nativeUnitTooltip then
            nativeUnitTooltip:HookScript("OnShow", ScaleOwnedUnitTooltip)
            nativeUnitTooltip:HookScript("OnHide", ReleaseScale)
        end
    end
    if nativeUnitTooltip and nativeUnitTooltip:IsShown() then ApplyScale(nativeUnitTooltip) end
    return nativeUnitTooltip ~= nil
end

local function OnCoreLoaded(self, _, addon)
    if addon ~= "MidnightSimpleUnitFrames" then return end
    BindOwnedUnitTooltip()
    self.context:RemoveEvent("ADDON_LOADED")
end

local function Shown()
    if M.active then ApplyScale() end
    Apply()
end
local function Built(tooltip)
    if tooltip ~= GameTooltip then
        SyncComparisons()
    elseif rulesEnabled then
        Apply()
    end
end

-- Post-calls run after the native item name was written. AppendText adds to
-- line one through the native API, without replacing its color or comparing
-- the item name. Ignore appended item sections and inaccessible headers.
local function ItemIcon(tooltip, data)
    if not M.config.itemHeaderIcon or NS.InCombat() or not S.Finite(data.id) or data.id <= 0
        or not tooltip.AppendText or not tooltip.GetPrimaryTooltipData then return end
    local primary = tooltip:GetPrimaryTooltipData()
    if not S.Public(primary) or not rawequal(primary, data) then return end
    local lines = data.lines
    if not S.Public(lines) or type(lines) ~= "table" or not canaccesstable(lines) then return end
    local name = lines[1]
    if not S.Public(name) or type(name) ~= "table" or not canaccesstable(name)
        or not S.Public(name.type) or name.type ~= Enum.TooltipDataLineType.ItemName
        or not S.Finite(name.lineIndex) or name.lineIndex ~= 1 or not S.PublicText(name.leftText) then return end
    local icon = C_Item.GetItemIconByID(data.id)
    if S.Finite(icon) and icon > 0 then tooltip:AppendText(("  |T%d:15:15|t"):format(icon)) end
end
-- The tooltip is Blizzard's again: its alpha, its scale, no key watch.
local function Released(tooltip)
    Reveal(tooltip)
    ReleaseScale()
    WatchReveal(false)
end

-- OnTooltipCleared (SetOwner, ClearLines) starts new content, possibly on a
-- tooltip that never hid. New native data is classified by its post-call.
-- Plain SetText/AddLine content is visible again after a clear.
local function Cleared(tooltip)
    if not concealed or tooltip ~= GameTooltip then return end
    Reveal(tooltip)
    WatchReveal(false)
end

-- OnShow handles first display; native data post-calls handle a rebuild of an
-- already visible tooltip; OnTooltipCleared releases a concealed tooltip that
-- is reused for plain content. All registrations are inert while disabled.
function M:Enable()
    if not self.hooked then
        GameTooltip:HookScript("OnShow", Shown)
        GameTooltip:HookScript("OnHide", Released)
        GameTooltip:HookScript("OnTooltipCleared", Cleared)
        self.hooked = true
    end
    local host = NS.HostBridge
    if host and host.UnitFrameNativeTooltip and not BindOwnedUnitTooltip() then
        self.context:Event("ADDON_LOADED", OnCoreLoaded, IN_COMBAT)
    end
    self:Refresh()
end

function M:Refresh()
    local c = self.config
    local combat = false
    rulesEnabled = false
    for i = 1, #TYPE_CHOICES do
        local choice = c[TYPE_CHOICES[i][1]]
        rulesEnabled = rulesEnabled or choice ~= ALWAYS
        combat = combat or choice == OUT_OF_COMBAT or choice == COMBAT_KEY
    end
    WatchCombat(combat)
    -- A scale-only profile has no work on each Blizzard tooltip rebuild.
    if rulesEnabled and not buildHooked then
        -- The manager shows comparisons at any time; the socket window builds its own without it.
        S.TooltipLines.Add(self, "AllTypes", Built, true)
        hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", SyncComparisons)
        buildHooked = true
    elseif not rulesEnabled then
        Reveal(GameTooltip)
        WatchReveal(false)
    end
    if c.itemHeaderIcon and not itemIconHooked then
        S.TooltipLines.Add(self, "Item", ItemIcon, true)
        itemIconHooked = true
    end
    if GameTooltip:IsShown() then ApplyScale() end
    if nativeUnitTooltip and nativeUnitTooltip:IsShown() then ApplyScale(nativeUnitTooltip) end
    Apply()
end

function M:Disable()
    Released(GameTooltip)
    WatchCombat(false)
    if nativeUnitTooltip then ReleaseScale(nativeUnitTooltip) end
    self.context:RemoveEvent("ADDON_LOADED")
end

S.Install("tooltipVisibility", M)
