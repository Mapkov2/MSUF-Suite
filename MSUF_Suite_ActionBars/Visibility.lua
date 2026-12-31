local _, P = ...
local NS, S = P.NS, P.Suite
-- Bar visibility. Each header owns one "vis" state driver (show / hide /
-- fade). At zero resting opacity the secure hover sensor owns visibility.
-- Partial fades and combat-sensitive context rules use alpha transitions.
-- Implicit prefixes mirror Blizzard: pet battles hide every bar; vehicles
-- with a vehicle UI hide bars 1-11, where Blizzard's OverrideActionBar owns
-- the screen (ActionBarController hides the main bar, stance bar and all
-- multibars then). Override bars keep bar 1 visible on the override page,
-- because a macro condition cannot tell a skinned override bar from the
-- plain one Blizzard shows on the main bar.
local AB = P.ActionBars
local M = AB.M
local ENUM = AB.ENUM
local VIS, BAR, TOOLTIP = ENUM.VISIBILITY, ENUM.BAR, ENUM.TOOLTIP
-- The state driver body of each visibility mode.
local MODES = {
    [VIS.ALWAYS] = "show", [VIS.COMBAT] = "[combat] show; hide", [VIS.OUT_OF_COMBAT] = "[combat] hide; show",
    [VIS.MOUSEOVER] = "fade", [VIS.MOUSEOVER_OR_COMBAT] = "[combat] show; fade", [VIS.NEVER] = "hide",
}
local PLACEABLE = { spell = true, item = true, macro = true, mount = true, companion = true, flyout = true, equipmentset = true,
    battlepet = true, petaction = true, outfit = true, toy = true }
-- Reveal bits: 2 = drag seen by Lua (out of combat), 4 = secure drag from a
-- suite button, 8 = placement preview, 16 = spellbook or macro panel open.
-- Bit 1 is never a reveal.
local REVEAL = {}
for _, bit in ipairs({ 2, 4, 8, 16 }) do
    REVEAL[bit] = {
        [true] = 'self:RunAttribute("msuf-reveal",' .. bit .. ',true)',
        [false] = 'self:RunAttribute("msuf-reveal",' .. bit .. ',false)',
    }
end
-- What Lua last set for its reveal bits (nil: unknown). Bit 4 is also set by
-- the restricted drag snippet, so it is never remembered; secureReveal says
-- it may be set and Lua has not cleared it since.
local revealed = {}
local secureReveal = true

local function HasForms()
    local forms = GetNumShapeshiftForms()
    forms = S.Finite(forms) and forms or 0
    return forms > 0, forms
end
AB.HasForms = HasForms

-- Driver string for one bar and visibility mode (catalog choice index).
-- reveal: panel and cursor reveals show enabled bars out of combat. They follow
-- the implicit pet battle and vehicle hides; a bar that is hidden outright
-- (Never, the gamepad rule, a stance bar without forms) stays hidden.
function AB.VisibilityDriver(index, mode, forms, gamepad, reveal)
    if gamepad and M.config[AB.KEYS[index].HideGamepad] then return "hide" end
    if mode == VIS.NEVER then return "hide" end
    -- Custom conditions only add fixed macro tests (Core/Catalog/ActionBars.lua);
    -- the implicit pet battle, vehicle, group and reveal prefixes stay first.
    if M.config[AB.KEYS[index].UseGlobalVisibility] then mode = NS.ActionBarVisibilityMode(M.config, index) end
    if mode == VIS.NEVER then return "hide" end
    local body = mode == VIS.CUSTOM and NS.ActionBarConditionBody(M.config, index) or MODES[mode] or "show"
    if reveal then body = "[nocombat] show; " .. body end
    if M.config[AB.KEYS[index].GroupOnly] then body = "[nogroup] hide; " .. body end
    if index == BAR.STANCE then
        if not forms then return "hide" end
        return "[petbattle][vehicleui][possessbar] hide; " .. body
    elseif index == BAR.PET then
        return "[petbattle][nopet] hide; " .. body
    end
    return "[petbattle][vehicleui] hide; " .. body
end

function AB.AnyGamepadHidden()
    for index = 1, AB.BAR_COUNT do if M.config[AB.KEYS[index].HideGamepad] then return true end end
    return false
end
-- Forever's gamepad interface state (Blizzard_SharedXML/Mainline/InputUtil.lua).
-- Retail has no IsGamepadUIEnabled; both callers gate on the Forever client.
local function GamepadUI()
    local enabled = InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
    if S.Public(enabled) and type(enabled) == "boolean" then return enabled end
end

function AB.GamepadHideActive()
    if not NS.Client.isForever or not AB.AnyGamepadHidden() or GamepadUI() ~= true then return false end
    local devices = C_GamePad.GetAllDeviceIDs()
    return S.Public(devices) and type(devices) == "table" and next(devices) ~= nil
end

-- Bits 2, 8 and 16 are set only here, so an unchanged request costs no
-- protected call (2026-11-10 traces: two per cursor change). Bit 4 is also
-- set by the restricted drag snippet, so it is never remembered.
function AB.Reveal(bit, on)
    on = on and true or false
    if bit ~= 4 and revealed[bit] == on then return true end
    if not (AB.grid and AB.Execute(AB.grid, REVEAL[bit][on])) then return false end
    if bit ~= 4 then revealed[bit] = on end
    return true
end

-- A stopped module reveals nothing it still remembers: the next start sets
-- every bit again.
function AB.ForgetReveal()
    for bit in pairs(revealed) do revealed[bit] = nil end
    secureReveal = true
end

-- Blizzard applies the drivers bar by bar in no fixed order: the hovered
-- bar's attribute can be a step behind, so its driver answers.
local function AnyHover()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and bar.hover then
            local state = bar.visDriver and SecureCmdOptionParse(bar.visDriver) or bar.header:GetAttribute("state-vis")
            if state == "fade" or state == "context" and bar.contextHover then return true end
        end
    end
    return false
end

local hud = NS.HUDVisibility
if hud then
    hud.Register("actionBars", function()
        if not M.active then return end
        for index = 1, AB.BAR_COUNT do
            local bar = AB.bars[index]
            if bar and bar.header then AB.UpdateAlpha(bar) end
        end
    end)
end

------------------------------------------------------------------ fade timing
-- The "Fade duration" setting. A bar's move between its faded and revealed
-- opacity is a native Alpha animation of its header: the engine ramps the
-- opacity, no Lua runs per frame (no OnUpdate, no timer) and the one script
-- is the animation's OnFinished. None of the calls is a protected function
-- (Blizzard_APIDocumentationGenerated marks IsProtectedFunction on neither
-- SimpleAnimGroup, SimpleAnim, SimpleAnimAlpha nor SetAlpha), so a fade also
-- runs in combat. The group is created out of combat by the visibility pass,
-- like every frame the suite makes. Blizzard fades its own frames the same
-- way (StatusTrackingBarContainerTemplate: Alpha animations on the frame).
-- The header's opacity is set to its final value when a fade starts, so
-- every reader sees it at once and a stopped animation leaves nothing behind.
local function FadeFinished(bar)
    bar.fade.startedAt = nil
    if M.active then AB.UpdateAlpha(bar) end
end

local function StopFade(bar)
    local fade = bar.fade
    if fade and fade.startedAt then
        fade.startedAt = nil
        fade.group:Stop()
    end
end
AB.StopBarFade = StopFade

-- Out of combat: the header's animation group exists while the bar has a fade
-- time, and its length follows the setting.
local function PrepareFade(bar, seconds)
    local fade = bar.fade
    if not fade then
        if seconds <= 0 then return end
        local group = bar.header:CreateAnimationGroup()
        fade = { group = group, alpha = group:CreateAnimation("Alpha"), seconds = 0 }
        group:SetScript("OnFinished", function() FadeFinished(bar) end)
        bar.fade = fade
    end
    if fade.seconds == seconds then return end
    fade.seconds = seconds
    if seconds > 0 then fade.alpha:SetDuration(seconds) else StopFade(bar) end
end

-- Moves the header from its last opacity to `alpha`, starting from wherever
-- a fade in progress stands (the ramp is linear).
local function StartFade(bar, last, alpha)
    local fade, now = bar.fade, GetTime()
    local from = NS.ActionBarFadeAlpha(fade, now, last)
    fade.from, fade.to, fade.startedAt = from, alpha, now
    fade.group:Stop()
    bar.header:SetAlpha(alpha)
    fade.alpha:SetFromAlpha(from)
    fade.alpha:SetToAlpha(alpha)
    fade.group:Play()
end

-- Alpha for one bar: bar opacity when shown; the fade opacity while a
-- mouseover bar is neither hovered nor revealed. With a fade time, the move
-- between those two takes that long. Custom bars can also fade back to
-- idle when their show conditions end. Entering combat stays immediate.
function AB.UpdateAlpha(bar, instant, sharedHover, skipWakePaint)
    if bar.hideHoverActive and (not bar.fade or bar.fade.seconds == 0) then
        return AB.UpdateHoverHideAlpha(bar, skipWakePaint)
    end
    local config, keys = M.config, bar.key
    local alpha = config[keys.Alpha] / 100
    local textAlpha = 1
    local state = bar.header:GetAttribute("state-vis")
    -- A driver hide can remove a button before its leave event. Interactive
    -- mouseover headers keep their own hover state across page changes.
    if state == "hide" and not bar.tracksHeaderHover then bar.hover = nil end
    local inContext = state == "context"
    local inFade = state == "fade" or inContext
    -- The panel reveal lives in the driver: out of combat it shows instead of
    -- fading, so a fade state never means an open spellbook.
    local allowHover = not inContext or bar.contextHover and (not bar.contextRequiresHover or bar.contextPass)
    local contextShown = inContext and bar.contextPass and not bar.contextRequiresHover
    local faded = inFade and not (S.editMode or (AB.dragging and config.showOnDrag) or contextShown
        or allowHover and (bar.hover or sharedHover
            or sharedHover == nil and config.mouseoverShowAll and AnyHover()))
    if faded then
        local fadeAlpha = allowHover and config[keys.FadeAlpha] / 100 or 0
        textAlpha = fadeAlpha == 0 and 0 or 1
        -- A separate motion sensor handles zero opacity, even when a native
        -- popup needs a shown parent or a Lua context changes during combat.
        alpha = fadeAlpha
    end
    if hud and not S.editMode and textAlpha ~= 0 then alpha = alpha * hud.Factor("actionBars", bar.hover) end
    local leavingShow = state == "fade" and bar.driverShown and faded
        and NS.ActionBarVisibilityMode(config, bar.index) == VIS.CUSTOM
    bar.driverShown = state == "show"
    local fading = not instant and bar.alpha ~= alpha and inFade and (bar.inFade or leavingShow) and bar.faded ~= faded
        and bar.fade ~= nil and bar.fade.seconds > 0
    -- A bar fading out is still on screen and keeps painting until its fade
    -- has ended (FadeFinished runs this pass again).
    local wasDormant = bar.paintDormant
    local dormant = textAlpha == 0 or bar.hideHoverActive and not bar.header:IsShown() or (state == "hide"
        and not bar.header:GetAttribute("forceshow"))
    local deferText = textAlpha == 0 and (fading or (bar.fade and bar.fade.startedAt and bar.alpha == alpha and not instant))
    if instant then StopFade(bar) end
    if deferText then dormant = wasDormant == true end
    if AB.SetBarDormant(bar, dormant) and not skipWakePaint and M.active and bar.owned then
        S.Dispatch(bar.native and AB.RefreshNativeBar or AB.Painter.PaintBar, bar)
    end
    bar.inFade, bar.faded = inFade, faded
    -- The text of a fading-out bar goes with the end of its fade (FadeFinished).
    if bar.textAlpha ~= textAlpha and not deferText then
        bar.textAlpha = textAlpha
        for i = 1, #bar.buttons do
            local overlay = bar.buttons[i].button.TextOverlayContainer
            if overlay then overlay:SetAlpha(textAlpha) end
        end
    end
    if bar.alpha ~= alpha then
        local last = bar.alpha
        bar.alpha = alpha
        if fading then
            StartFade(bar, last, alpha)
        else
            StopFade(bar)
            bar.header:SetAlpha(alpha)
        end
    end
end

function AB.UpdateAllAlpha()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar then AB.UpdateAlpha(bar) end
    end
end

local function UpdateSharedHover()
    local sharedHover = AnyHover()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and bar.inFade then AB.UpdateAlpha(bar, nil, sharedHover) end
    end
end

-- The mouse entered or left a bar, or a hovered bar changed its state: bars
-- that reveal together follow.
function AB.HoverChanged(bar)
    AB.UpdateAlpha(bar)
    if M.config.mouseoverShowAll then UpdateSharedHover() end
end

-- The bar whose button Blizzard's spell flyout hangs on, open or just closed.
local function FlyoutBar()
    local parent = SpellFlyout:GetParent()
    local rec = parent and AB.records[parent]
    return rec and rec.bar
end

local function SetHover(bar, on)
    if bar.hover == on then return end
    bar.hover = on
    AB.HoverChanged(bar)
end

-- Whether the bar's "Show tooltips" setting lets its buttons show one now.
local function TooltipAllowed(bar)
    local mode = M.config[bar.key.Tooltip]
    return mode == TOOLTIP.ALWAYS or (mode == TOOLTIP.OUT_OF_COMBAT and not NS.InCombat())
end

local function KeybindModeOpen()
    local frame = AB.Frame("QuickKeybindFrame")
    return frame ~= nil and frame:IsShown()
end

-- The tooltip of the button the mouse entered. The suite shows its own
-- buttons' (AB.ShowTooltip). Blizzard's reused buttons show theirs in their
-- own OnEnter, so where the setting says no, this post-hook takes it away
-- again; Quick Keybind mode keeps Blizzard's binding tooltip. No tooltip
-- method is hooked.
function AB.UpdateButtonTooltip(button)
    local rec = M.active and AB.records[button]
    if not rec or not NS.Safety.IsTooltipOwned(button) then return end
    if rec.filled and TooltipAllowed(rec.bar) then AB.ShowTooltip(rec) else GameTooltip:Hide() end
end

local function ButtonTooltip(rec)
    local allowed = TooltipAllowed(rec.bar)
    if rec.owned and not rec.native then
        if allowed then AB.ShowTooltip(rec) end
    elseif not allowed and not KeybindModeOpen() then
        NS.Safety.HideOwnedTooltip(rec.button)
    end
end

-- Insecure post-hooks on suite headers and on every bar button (including
-- the adopted Blizzard ones); they only change alpha and tooltips.
local function Enter(frame)
    if not M.active then return end
    local rec = AB.records[frame]
    local bar = rec and rec.bar or AB.headers[frame]
    if not bar then return end
    -- A secure reveal can run OnShow before this post-hook. Its own
    -- header is already current but shared partial fades still need the edge.
    if frame == bar.hoverSensor and bar.hover and M.config.mouseoverShowAll then
        UpdateSharedHover()
    else
        SetHover(bar, true)
    end
    if rec then ButtonTooltip(rec) end
end
local function Leave(frame)
    if not M.active then return end
    local rec = AB.records[frame]
    local bar = rec and rec.bar or AB.headers[frame]
    if not bar then return end
    if rec and rec.owned and not rec.native then NS.Safety.HideOwnedTooltip(frame) end
    -- Only a mouseover bar needs to stay open for its flyout, also while the
    -- pointer crosses the gap to it (FlyoutClosed ends that). Always-visible
    -- bars get no further leave event when the pointer exits a gap or popup.
    SetHover(bar, bar.tracksHeaderHover and bar.header:IsShown()
        and (bar.header:IsMouseOver() or SpellFlyout:IsShown() and FlyoutBar() == bar) or false)
end
-- A key can open the Blizzard popup without ever entering its launcher.
-- The popup inherits its parent button's opacity.
local function FlyoutOpened()
    local bar = M.active and FlyoutBar()
    if bar and bar.hoverHideBlockerSlot and bar.inFade and bar.header:IsVisible() then SetHover(bar, true) end
end
local function FlyoutClosed()
    local bar = M.active and FlyoutBar()
    if bar and bar.hover and bar.tracksHeaderHover then
        SetHover(bar, bar.header:IsVisible() and bar.header:IsMouseOver())
    end
end
function AB.HookHover(frame)
    if not AB.hovered then
        AB.hovered = {}
        NS.Safety.HookScript(SpellFlyout, "OnShow", FlyoutOpened)
        NS.Safety.HookScript(SpellFlyout, "OnHide", FlyoutClosed)
    end
    if AB.hovered[frame] then return end
    AB.hovered[frame] = true
    frame:HookScript("OnEnter", Enter)
    frame:HookScript("OnLeave", Leave)
    local rec = AB.records[frame]
    if rec and rec.owned and not rec.native then frame:HookScript("OnHide", NS.Safety.HideOwnedTooltip) end
end

local function SetForced(bar, name, value)
    value = value or nil
    if bar.header:GetAttribute(name) == value then return false end
    bar.header:SetAttribute(name, value)
    return true
end

-- Blizzard's UpdateVisibility keeps externally disabled bars hidden before
-- applying its grid reveal. Use the same driver for panels and cursor drags:
-- Never/gamepad/form gates and secure pet-battle/vehicle conditions stay first.
local function ApplyVisibilityDriver(bar, config, forms, gamepad)
    local reveal = AB.panelsOpen or (AB.dragging and config.showOnDrag)
    local driver = AB.VisibilityDriver(bar.index, config[bar.key.Visibility], forms, gamepad, reveal)
    if bar.visDriver ~= driver then
        bar.visDriver = driver
        RegisterStateDriver(bar.header, "vis", driver)
    end
end

-- Drag reveal: empty slots appear (bit 2) and, with showOnDrag, enabled bars
-- show while something placeable is on the cursor. Out of combat only;
-- combat drags from suite buttons use the secure bit 4 instead.
function AB.ApplyDrag()
    if AB.panelPending and not NS.IsCombatLocked() then AB.SyncPanelReveal() end
    local kind, id = GetCursorInfo()
    local dragging = S.Public(kind) and PLACEABLE[kind] or false
    local wasDragging = AB.dragging
    if dragging or AB.flyoutDrag then AB.FlyoutEdit.CursorChanged(kind, id) end
    AB.dragging = dragging
    if dragging then secureReveal = true end
    if NS.IsCombatLocked() then
        if dragging ~= wasDragging then AB.UpdateAllAlpha() end
        AB.dragPending = true
        return
    end
    AB.dragPending = nil
    AB.Reveal(2, dragging)
    if not dragging and secureReveal and AB.Reveal(4, false) then secureReveal = false end
    local forms, gamepad = HasForms(), AB.GamepadHideActive()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar then
            ApplyVisibilityDriver(bar, M.config, forms, gamepad)
            AB.SyncHoverHide(bar, M.config)
            AB.UpdateAlpha(bar)
        end
    end
end

-- Bag sorting storms showgrid/hidegrid; a 50 ms settle absorbs them.
local function Settle()
    AB.settling = nil
    if M.active then AB.ApplyDrag() end
end
function AB.CursorChanged(force)
    -- A pickup from a suite button sets bit 4 in restricted code; the cursor
    -- holds something placeable at this event even if the drag is over
    -- before the settle runs.
    local kind, id = GetCursorInfo()
    local readable = S.Public(kind)
    local dragging = readable and PLACEABLE[kind]
    if dragging or AB.flyoutDrag then AB.FlyoutEdit.CursorChanged(kind, id) end
    if not readable or dragging then secureReveal = true end
    if not force and readable and not dragging and not AB.dragging and not AB.dragPending
        and not AB.panelPending and not secureReveal and not AB.flyoutDrag then
        return
    end
    if AB.settling then return end
    AB.settling = true
    C_Timer.After(0.05, Settle)
end

-- Driver, preview forcing and header mouse motion of one bar. A driver is
-- re-registered only when its string changes (re-registering blinks the bar).
local function ApplyBarVisibility(bar, config, forms, gamepad, instant)
    local keys = bar.key
    local mode = NS.ActionBarVisibilityMode(config, bar.index)
    local forced = SetForced(bar, "forceshow", S.editMode and mode ~= VIS.NEVER)
    ApplyVisibilityDriver(bar, config, forms, gamepad)
    -- The driver only re-runs the handler when its state changes.
    if forced then AB.Execute(bar.header, AB.SNIPPET.VIS) end
    local hover, fade = NS.ActionBarHoverFade(config, bar.index, mode)
    -- EnableMouseMotion alone leaves the header non-interactive on
    -- Forever. Buttons continue to receive their own clicks.
    bar.header:EnableMouse(hover and not config[keys.ClickThrough])
    bar.header:EnableMouseMotion(hover)
    bar.tracksHeaderHover = hover
    AB.HookHover(bar.header)
    for i = 1, #bar.buttons do AB.HookHover(bar.buttons[i].button) end
    if not fade then bar.hover = nil end
    PrepareFade(bar, config[keys.FadeDuration])
    AB.SyncHoverHide(bar, config, mode)
    AB.UpdateAlpha(bar, instant)
end

-- Applies visibility to the bars in the set `only` (nil: every bar, plus
-- the placement preview reveal).
function AB.ApplyVisibility(only, instant)
    if NS.IsCombatLocked() then return end
    AB.SyncVisibilityContexts()
    local config, forms, gamepad = M.config, HasForms(), AB.GamepadHideActive()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and (not only or only[bar]) then ApplyBarVisibility(bar, config, forms, gamepad, instant) end
    end
    if not only then AB.Reveal(8, S.editMode == true) end
end

-- The spellbook's status uses Blizzard's bar visibility, even when those
-- buttons are displayed by the Suite. Bar 10 has no Blizzard action slots.
-- Correct just the rendered status line on the spellbook's own hover path.
local SPELLBOOK_PAGE = "PlayerSpellsFrame.SpellBookFrame.DisplayedSpellsChanged"
local spellBookRows = {}
local watchingSpellBook

function AB.StopVisibility()
    AB.StopVisibilityContexts()
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar then
            if bar.visDriver then
                UnregisterStateDriver(bar.header, "vis")
                bar.visDriver = nil
            end
            SetForced(bar, "forceshow", nil)
            AB.StopHoverHide(bar)
            bar.header:SetAttribute("state-vis", "hide")
            AB.Execute(bar.header, AB.SNIPPET.VIS)
            StopFade(bar)
            bar.hover, bar.inFade, bar.faded, bar.driverShown = nil, nil, nil, nil
        end
    end
    AB.dragging, AB.dragPending = nil, nil
    AB.ForgetReveal()
    if watchingSpellBook then
        EventRegistry:UnregisterCallback(SPELLBOOK_PAGE, spellBookRows)
        watchingSpellBook = nil
    end
end

-- The toggle bindings. Settings are locked in combat, so a toggle pressed
-- there switches the bar when combat ends (pressing it again cancels) and
-- says so in chat. A plain event frame carries the wait: it works whether
-- or not the bars run.
local queuedToggles, toggleFrame = {}, nil
local function SwitchBar(index)
    local values = NS.ActionBarSwitchValues(S.Config("actionbars"), index)
    return values ~= nil and S.SetMany("actionbars", values) == true
end
local function RunQueuedToggles()
    if NS.InCombat() then return end
    if toggleFrame then toggleFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    for index in pairs(queuedToggles) do
        queuedToggles[index] = nil
        SwitchBar(index)
    end
end
local function FlushToggles()
    if NS.IsCombatLocked() then return end
    if NS.InCombat() and NS.CombatGate then
        if toggleFrame then toggleFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
        NS.CombatGate.RunOrDefer("actionbars:toggle-bindings", RunQueuedToggles)
        return
    end
    if NS.CombatGate then NS.CombatGate.Cancel("actionbars:toggle-bindings") end
    RunQueuedToggles()
end
local function QueueToggle(index)
    local title = S.Text(NS.ActionBarTitles[index])
    if queuedToggles[index] then
        queuedToggles[index] = nil
        if not next(queuedToggles) then
            if toggleFrame then toggleFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
            if NS.CombatGate then NS.CombatGate.Cancel("actionbars:toggle-bindings") end
        end
        S.Print(S.Text("%s stays as it is."):format(title))
        return
    end
    queuedToggles[index] = true
    if not NS.IsCombatLocked() and NS.CombatGate then
        NS.CombatGate.RunOrDefer("actionbars:toggle-bindings", RunQueuedToggles)
    else
        if not toggleFrame then
            toggleFrame = S.CreateFrame("Frame")
            toggleFrame:SetScript("OnEvent", FlushToggles)
        end
        toggleFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
    S.Print(S.Text("%s switches when combat ends."):format(title))
end
function S.ToggleActionBar(index)
    if not AB.Available(index) then return false end
    if queuedToggles[index] or NS.InCombat() then
        QueueToggle(index)
        return false
    end
    return SwitchBar(index)
end

local function EnabledSpellBar(index)
    local bar = AB.bars[index]
    if bar and NS.ActionBarVisibilityMode(M.config, index) ~= VIS.NEVER then return bar end
end

local function HasDirectSpell(info, actionID)
    local bar = EnabledSpellBar(BAR.INDEPENDENT)
    if not bar then return false end
    local spellID = NS.Safety.Field(info, "spellID")
    for index = 1, AB.Count(bar, M.config) do
        local action = bar.buttons[index].virtualAction
        if action and action.kind == "spell" and (action.id == actionID or action.id == spellID) then return true end
    end
    return false
end

local function HasSpellBookAction(info)
    local actionID = NS.Safety.Field(info, "actionID")
    if not S.Finite(actionID) or actionID <= 0 then return false end
    if HasDirectSpell(info, actionID) then return true end
    -- Like Blizzard's hover highlight, query by spell and intersect with the
    -- current slots. The Suite's buttons use keyboard/mouse storage slots.
    local slots = C_ActionBar.FindSpellActionButtons(actionID)
    if not S.Public(slots) or type(slots) ~= "table" or not canaccesstable(slots) or #slots == 0 then return false end
    local found = {}
    for index = 1, #slots do
        local slot = slots[index]
        if S.Finite(slot) then found[slot] = true end
    end
    for barIndex = BAR.MAIN, BAR.INDEPENDENT - 1 do
        local bar = EnabledSpellBar(barIndex)
        if bar then
            for index = 1, AB.Count(bar, M.config) do
                local slot = S.ActionBarPreviewSlot(barIndex, index)
                if slot and found[slot] then return true end
            end
        end
    end
    return false
end

local function CorrectSpellBookTooltip(row)
    if not M.active or NS.InCombat() or (NS.Client.isForever and GamepadUI() ~= false) then return end
    local Field = NS.Safety.Field
    local tooltip = GameTooltip
    local button = Field(row, "Button")
    if not button or NS.Safety.IsForbidden(tooltip) or not tooltip:IsShown() then return end
    local owner = tooltip:GetOwner()
    if not S.Public(owner) or owner ~= button then return end
    local status = Field(row, "actionBarStatus")
    if not S.Finite(status) then return end
    local warning = S.PublicText(SpellSearchUtil.GetTooltipForActionBarStatus(status))
    if not warning or warning == "" then return end
    local info = Field(row, "spellBookItemInfo")
    if Field(info, "itemType") ~= Enum.SpellBookItemType.Spell or not HasSpellBookAction(info) then return end
    for index = tooltip:NumLines(), 2, -1 do
        local line = tooltip:GetLeftLine(index)
        if line and S.PublicText(line:GetText()) == warning then
            line:SetText("")
            tooltip:Show()
            return
        end
    end
end

local function WatchSpellBookRows()
    if not M.active or not PlayerSpellsFrame then return end
    local Field = NS.Safety.Field
    local book = Field(PlayerSpellsFrame, "SpellBookFrame")
    local paged = Field(book, "PagedSpellsFrame")
    local getFrames = Field(paged, "GetFrames")
    if not getFrames then return end
    if not watchingSpellBook then
        EventRegistry:RegisterCallback(SPELLBOOK_PAGE, WatchSpellBookRows, spellBookRows)
        watchingSpellBook = true
    end
    local frames = getFrames(paged)
    if not S.Public(frames) or type(frames) ~= "table" or not canaccesstable(frames) then return end
    for index = 1, #frames do
        local row = frames[index]
        if Field(row, "OnIconEnter") and not spellBookRows[row] then
            hooksecurefunc(row, "OnIconEnter", CorrectSpellBookTooltip)
            spellBookRows[row] = true
            CorrectSpellBookTooltip(row)
        end
    end
end

local panelHooks = {}
local function PanelChanged()
    if M.active then AB.SyncPanelReveal() end
end
local function WatchPanel(panel)
    if not panel or NS.Safety.IsForbidden(panel) then return false end
    if not panelHooks[panel] then
        panelHooks[panel] = true
        panel:HookScript("OnShow", PanelChanged)
        panel:HookScript("OnHide", PanelChanged)
    end
    return panel:IsVisible()
end
-- In combat the reveal waits: PLAYER_REGEN_ENABLED flushes it (Events.lua).
function AB.SyncPanelReveal()
    local quickOpen = WatchPanel(AB.Frame("QuickKeybindFrame"))
    -- Binding surfaces are unprotected: close them immediately even if the
    -- protected bar/grid restoration has to wait for combat to end.
    AB.SyncQuickKeybind(quickOpen)
    if NS.IsCombatLocked() then
        AB.panelPending = true
        return
    end
    AB.panelPending = nil
    -- Retail and Forever keep the spellbook in Blizzard_PlayerSpells, which
    -- loads on demand.
    local spellbook = PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame
    WatchSpellBookRows()
    local spellbookOpen, macroOpen = WatchPanel(spellbook), WatchPanel(MacroFrame)
    local open = quickOpen or (M.config.showOnPanels and (spellbookOpen or macroOpen)) or false
    if open == AB.panelsOpen then return end
    AB.panelsOpen = open
    AB.Reveal(16, open)
    AB.ApplyVisibility()
end

-- Cast, instance and gliding conditions affect only the existing alpha
-- owner. Secure unit/macro conditions continue owning protected visibility.
-- One shared snapshot per event; listeners exist only for requested inputs.
local contextBars, contextEvents = {}, {}
local visibilityContext = { casting = false, skyriding = false, inInstance = false, instanceType = "none" }
local castWanted, instanceWanted, glideWanted = false, false, false
local CAST_EVENTS = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP" }
local CONTEXT_IN_COMBAT = { inCombat = true }

local function ApplyContext(bar)
    bar.contextPass = NS.ActionBarContextPasses(M.config, bar.index, visibilityContext)
    if bar.contextRequiresHover then bar.contextHover = bar.contextPass end
end

local function ContextChanged()
    -- AnyHover must see every bar's new eligibility before the first alpha update.
    local sharedChanged = false
    for i = 1, #contextBars do
        local bar = contextBars[i]
        local previous = bar.contextHover
        ApplyContext(bar)
        if bar.hover and bar.inFade and previous ~= bar.contextHover and M.config.mouseoverShowAll then
            sharedChanged = true
        end
    end
    if sharedChanged then
        UpdateSharedHover()
    else
        for i = 1, #contextBars do AB.UpdateAlpha(contextBars[i]) end
    end
end

local function ReadCasting()
    -- UnitDocumentation marks isTradeskill (return 6) NeverSecret on both
    -- APIs. False still means a cast exists; names can be secret in combat.
    local cast = select(6, UnitCastingInfo("player"))
    local channel = select(6, UnitChannelInfo("player"))
    if S.Public(cast) and S.Public(channel) then visibilityContext.casting = cast ~= nil or channel ~= nil end
end

local function CastChanged(_, event)
    if not M.active then return end
    local previous = visibilityContext.casting
    -- Event identity supplies the initial state even when names are secret.
    visibilityContext.casting = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_EMPOWER_START"
    ReadCasting()
    if visibilityContext.casting == previous then return end
    ContextChanged()
end

local function ReadZone()
    if instanceWanted then
        local inside, kind = IsInInstance()
        visibilityContext.inInstance = S.Public(inside) and inside == true
        visibilityContext.instanceType = S.Public(kind) and type(kind) == "string" and kind or "none"
    end
    if glideWanted then
        local gliding = C_PlayerInfo.GetGlidingInfo()
        visibilityContext.skyriding = S.Public(gliding) and gliding == true
    end
end

function AB.VisibilityZoneChanged()
    if not castWanted and not instanceWanted and not glideWanted then return end
    if castWanted then ReadCasting() end
    ReadZone()
    ContextChanged()
end

local function ListenContext(event, wanted, handler, unit)
    if wanted and not contextEvents[event] then
        M.context:Event(event, handler, CONTEXT_IN_COMBAT, unit)
        contextEvents[event] = true
    elseif not wanted and contextEvents[event] then
        M.context:RemoveEvent(event)
        contextEvents[event] = nil
    end
end

function AB.SyncVisibilityContexts()
    for i = #contextBars, 1, -1 do contextBars[i] = nil end
    castWanted, instanceWanted, glideWanted = false, false, false
    for index = 1, AB.BAR_COUNT do
        local bar, config = AB.bars[index], M.config
        if bar and NS.ActionBarVisibilityMode(config, index) == VIS.CUSTOM and NS.ActionBarHasContext(config, index) then
            local p = NS.ActionBarVisibilityPrefix(config, index)
            bar.contextHover = config[p .. "CondMouseover"] == true
            bar.contextRequiresHover = bar.contextHover and config[p .. "CondCombine"] == ENUM.COMBINE.ALL
            contextBars[#contextBars + 1] = bar
            castWanted = castWanted or (config[p .. "CondCasting"] or 1) > 1
            instanceWanted = instanceWanted or (config[p .. "CondInstance"] or 1) > 1
            glideWanted = glideWanted or not NS.Client.isForever and (config[p .. "CondSkyriding"] or 1) > 1
        end
    end
    if castWanted then ReadCasting() end
    ReadZone()
    for i = 1, #contextBars do ApplyContext(contextBars[i]) end
    for i = 1, #CAST_EVENTS do ListenContext(CAST_EVENTS[i], castWanted, CastChanged, "player") end
    ListenContext("ZONE_CHANGED_NEW_AREA", instanceWanted or glideWanted, AB.VisibilityZoneChanged)
    ListenContext("PLAYER_IS_GLIDING_CHANGED", glideWanted, AB.VisibilityZoneChanged)
end

function AB.StopVisibilityContexts()
    for event in pairs(contextEvents) do
        M.context:RemoveEvent(event)
        contextEvents[event] = nil
    end
    for i = #contextBars, 1, -1 do contextBars[i] = nil end
    castWanted, instanceWanted, glideWanted = false, false, false
end
