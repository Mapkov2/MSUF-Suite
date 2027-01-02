local _, private = ...
local NS = private.NS
local Finite = NS.Finite
local IsSecret = NS.IsSecret or function(value) return not NS.Public(value) end
local Style = NS.NameplateStyle
local TARGET_OF = {}
for i = 1, 150 do TARGET_OF["nameplate" .. i] = "nameplate" .. i .. "target" end
local Mode = private.Mode
local Roles = private.Roles
local Kinds = NS.NameplateKinds
local KEEP, CUSTOM, HIDE = Mode.KEEP, Mode.CUSTOMIZE, Mode.HIDE
-- Blizzard's target / focus border (healthBar.selectedBorder) and the dimming
-- of every other plate (healthBar.deselectedOverlay).
-- NamePlateHealthBarMixin:UpdateSelectionBorder (Blizzard_NamePlateHealthBar.lua
-- :90-116 on live, ptr2 and forever) shows them on target and focus changes
-- and colors the border from NAMEPLATE_BORDER_*_COLOR. A post-hook repaints
-- only what the player chose; Blizzard keeps deciding what shows, and its
-- color globals are only read, never written.
-- inUse: a choice leaves Blizzard's look or a plate still carries one. The
-- plate pass (Skin.lua Paint) skips this module entirely otherwise.
-- highlights[scope]: the plate type draws its outline here (its highlight plan exists).
local Selection = { inUse = false, highlights = {} }
private.Selection = Selection
-- The fade owner updates the saved alpha while the outline hides this texture.
Selection.hiddenBackground = setmetatable({}, { __mode = "k" })

-- Styled regions and the native health backdrop opacity saved for restoration.
local plates = setmetatable({}, { __mode = "k" })
local plateRecords = setmetatable({}, { __mode = "k" })
local badges = setmetatable({}, { __mode = "k" })
local hookedBadges = setmetatable({}, { __mode = "k" })
-- What each plate type's plates get (Configure): the border and dim modes and colors, the highlight plan, whether
-- the outline is off and whether the native outline backdrop goes.
local looks = {}
for _, scope in ipairs(Kinds.List) do looks[scope] = {} end
local used, mouseoverUsed = false, false
local revision, hooked = 0, false
local original
local pending = setmetatable({}, { __mode = "k" })
local retryFrame
local owner

function Selection.Bind(module) owner = module end

local function RetryPlate(uf)
    if owner and uf and NS.IsCombatLocked() then owner.pendingPlates[uf] = true end
end

local function DeferRestore(health)
    pending[health] = true
    if not NS.IsCombatLocked() then return end
    if not retryFrame then
        retryFrame = CreateFrame("Frame")
        retryFrame:SetScript("OnEvent", function(frame)
            frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
            for bar in pairs(pending) do Selection.Restore(bar) end
        end)
    end
    retryFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function Safe(region)
    return region and not NS.Safety.IsForbidden(region)
end

local function Writable(region)
    if IsSecret(region) or not region or NS.Safety.IsForbidden(region) then return false end
    local allowed = region:CanBeAccessedInContext()
    return not IsSecret(allowed) and allowed == true
end

-- Blizzard's own border color for the plate's state (Restore).
local function NativeColor(health, badge)
    local target, focus = health.isTarget, health.isFocus
    if badge then
        if not IsSecret(target) and target == true then return NamePlateConstants.TARGET_BORDER_COLOR end
        if not IsSecret(focus) and focus == true then return NamePlateConstants.FOCUS_TARGET_BORDER_COLOR end
        return
    end
    if not IsSecret(target) and target == true then return NAMEPLATE_BORDER_TARGET_COLOR end
    if not IsSecret(focus) and focus == true then return NAMEPLATE_BORDER_FOCUS_TARGET_COLOR end
end

-- isTarget / isFocus can be secret on restricted maps. Only a known focus
-- that is not known as the target takes the focus color.
local function CustomColor(health, look)
    local target, focus = health.isTarget, health.isFocus
    local isTarget = not IsSecret(target) and target == true
    local isFocus = not IsSecret(focus) and focus == true
    return (isFocus and not isTarget) and look.focusRGB or look.targetRGB
end

-- The textures stay anchored and Blizzard still owns their shown state.
local function HiddenAlpha(texture, originalAlpha, hide)
    if hide and originalAlpha == nil then
        local alpha = texture:GetAlpha()
        if NS.Finite(alpha) then
            texture:SetAlpha(0)
            return alpha
        end
        return nil, false
    elseif not hide and originalAlpha ~= nil then
        texture:SetAlpha(originalAlpha)
        return nil
    end
    return originalAlpha
end

local function PaintBorder(owner, state, colorOnly, badge)
    if colorOnly and state.mode == CUSTOM and not state.highlightSelection then
        local target, focus = owner.isTarget, owner.isFocus
        if not IsSecret(target) and target ~= true and not IsSecret(focus) and focus ~= true then return true end
    end
    local frame = owner.selectedBorder
    if not Writable(frame) then return NS.Public(frame) and frame == nil end
    local applied
    if not colorOnly then
        state.border, applied = HiddenAlpha(frame, state.border, state.mode == HIDE or state.highlightSelection)
    end
    if state.mode == CUSTOM and not state.highlightSelection then
        local rgb = CustomColor(owner, state.look)
        frame:SetVertexColor(rgb[1], rgb[2], rgb[3])
        state.colored = true
    elseif state.colored then
        local color = NativeColor(owner, badge)
        if color then frame:SetVertexColor(color.r, color.g, color.b) end
        state.colored = nil
    end
    return applied ~= false
end

local function PaintDim(health, state, alpha)
    if not alpha and not state.dimBase then return true end
    local overlay = health.deselectedOverlay
    if not Writable(overlay) then return NS.Public(overlay) and overlay == nil end
    if not state.dimBase then
        local originalAlpha = overlay:GetAlpha()
        if not Finite(originalAlpha) then return false end
        state.dimBase, state.dim = originalAlpha, originalAlpha
    end
    local value = alpha or state.dimBase
    if alpha and state.look.dim == KEEP then value = alpha * state.dimBase end
    if value ~= state.dim then
        overlay:SetAlpha(value)
        state.dim = value
    end
    if alpha and value == 0 then
        if not state.dimHidden then
            local shown = overlay.IsShown and overlay:IsShown()
            state.dimWasShown = IsSecret(shown) or shown == true
            state.dimHidden = true
        end
        overlay:Hide()
    elseif state.dimHidden then
        if state.dimWasShown then overlay:Show() end
        state.dimHidden, state.dimWasShown = nil, nil
    end
    if not alpha then state.dimBase, state.dim, state.dimHidden, state.dimWasShown = nil, nil, nil, nil end
    return true
end

local function Paint(health, state, colorOnly)
    local painted = PaintBorder(health, state, colorOnly)
    if colorOnly then return end
    return PaintDim(health, state, state.styled and state.look.dimAlpha) and painted
end

local function OnUpdateBadge(badge)
    local state = badges[badge]
    if state and state.mode == CUSTOM then PaintBorder(badge, state, true, true) end
end

local function RestoreBorder(owner, state, badge)
    if state.border == nil and not state.colored then return true end
    if not Safe(owner) then return false end
    local frame = owner.selectedBorder
    if not Writable(frame) then return false end
    state.border = HiddenAlpha(frame, state.border, false)
    if state.colored then
        local color = NativeColor(owner, badge)
        if color then frame:SetVertexColor(color.r, color.g, color.b) end
        state.colored = nil
    end
    return true
end

local function PaintBadge(state, badge)
    local mode = state.highlightSelection and HIDE or state.mode
    if mode == KEEP and not state.badge then return true end
    if state.badge and (state.badge ~= badge or mode == KEEP) then
        if not RestoreBorder(state.badge, badges[state.badge], true) then return false end
        badges[state.badge], state.badge = nil, nil
    end
    if mode == KEEP or not Safe(badge) or not Safe(badge.selectedBorder) then return true end
    local visual = badges[badge]
    if not visual then
        visual = {}
        badges[badge], state.badge = visual, badge
    end
    if mode == CUSTOM and not hookedBadges[badge] and badge.UpdateSelectionBorder then
        hooksecurefunc(badge, "UpdateSelectionBorder", OnUpdateBadge)
        hookedBadges[badge] = true
    end
    visual.mode, visual.look = mode, state.look
    return PaintBorder(badge, visual, false, true)
end

-- Forever draws an oversized native backdrop on the bar; Classic uses the
-- Nameplate-Border texture there. Keep its anchors for the selection border.
local function PaintBackground(health, state, hide)
    local texture = health.bgTexture
    if not NS.Public(texture) then return false end
    if not texture then return true end
    if not Writable(texture) then return false end
    local alpha, applied = HiddenAlpha(texture, state.background, hide)
    if applied ~= false then
        if hide then
            if state.bgHidden == nil then
                local shown = texture.IsShown and texture:IsShown()
                state.bgWasShown = IsSecret(shown) or shown == true
                state.bgHidden = true
            end
            texture:Hide()
        elseif state.bgHidden then
            if state.bgWasShown then texture:Show() end
            state.bgHidden, state.bgWasShown = nil, nil
        end
    end
    state.background = alpha
    Selection.hiddenBackground[texture] = alpha and state or nil
    return applied ~= false
end

-- Asset restoration can reset the texture's alpha/shown state after the normal plate pass.
function Selection.RepaintBackground(health)
    local state = plates[health]
    if not state or not state.hideBackground or state.background == nil then return end
    local texture = health.bgTexture
    if Writable(texture) then
        texture:SetAlpha(0)
        texture:Hide()
    end
end

local function PaintOutline(health, state, deferBorder)
    if not Safe(health) then return end
    local plan = state.look.plan
    local target, focus = health.isTarget, health.isFocus
    local publicTarget = not IsSecret(target)
    local color, selected, width = Style.HighlightColor(plan, publicTarget and target == true,
        not IsSecret(focus) and focus == true, state.aggro, state.mouseover)
    local visual = state.outline
    local size = color and width or state.outlineSize
    local hex = color or state.outlineColor
    if visual.borderSize ~= size or size > 0 and visual.borderColor ~= hex then
        Style.PaintBorder(visual, health, size, hex)
    end
    local override = publicTarget and (selected == true or plan.hideTarget and target == true) or nil
    if override ~= state.highlightSelection then
        state.highlightSelection = override
        if not deferBorder then
            local painted = PaintBorder(health, state, false)
            local badge = PaintBadge(state, state.levelBadge)
            if not painted or not badge then
                state.revision = nil
                RetryPlate(state.uf)
            end
        end
    end
end

local function ReadAggro(unit)
    if IsSecret(unit) or type(unit) ~= "string" then return false end
    local status = UnitThreatSituation("player", unit)
    if Finite(status) then return status >= 2 end
    -- Solo fights can have a visible NPC target even without a threat result.
    if Roles.grouped then return false end
    local combat = UnitAffectingCombat(unit)
    if IsSecret(combat) or combat ~= true then return false end
    local player = UnitIsPlayer(unit)
    if IsSecret(player) or player ~= false then return false end
    local attacksPlayer = UnitIsUnit(TARGET_OF[unit] or (unit .. "target"), "player")
    return not IsSecret(attacksPlayer) and attacksPlayer == true
end

Selection.ReadAggro = ReadAggro

function Selection.ThreatChanged(health, unit)
    if not Selection.aggroEnabled then return end
    local state = plates[health]
    if not state or not state.highlight or not state.look.aggro then return end
    local aggro = ReadAggro(unit)
    if aggro == state.aggro then return end
    state.aggro = aggro
    PaintOutline(health, state)
end

function Selection.HighlightMouseover(uf, current)
    if not mouseoverUsed or not Safe(uf) then return end
    local container = uf.HealthBarsContainer
    if IsSecret(container) or not container then return end
    local health = container.healthBar
    if IsSecret(health) then return end
    local state = health and plates[health]
    if not state or not state.highlight or state.mouseover == current or not Safe(health) then return end
    local plan = state.look.plan
    if not plan or not plan.mouseover then return end
    state.mouseover = current
    PaintOutline(health, state)
end

-- Runs after Blizzard updates the target or focus border. It also updates
-- the shared outline when the plate changes selection state.
local function OnUpdateSelection(health)
    local state = plates[health]
    if not state then return end
    if state.dimHidden then
        local overlay = health.deselectedOverlay
        if Writable(overlay) then
            local shown = overlay.IsShown and overlay:IsShown()
            state.dimWasShown = IsSecret(shown) or shown == true
            overlay:Hide()
        end
    end
    if state.highlight and state.look.plan then PaintOutline(health, state) end
    if state.mode == CUSTOM and not state.highlightSelection then Paint(health, state, true) end
end

-- One hook per method and session (a secure hook cannot be removed), first
-- needed when a choice leaves Keep. Health bars made before it get their own.
local function Hook(health)
    if not hooked then
        original = NamePlateHealthBarMixin.UpdateSelectionBorder
        hooksecurefunc(NamePlateHealthBarMixin, "UpdateSelectionBorder", OnUpdateSelection)
        hooked = true
    end
    -- A hooked method is no longer the original: each frame is hooked once.
    if health.UpdateSelectionBorder == original then
        hooksecurefunc(health, "UpdateSelectionBorder", OnUpdateSelection)
    end
end

local function Restore(health, state)
    state.highlight, state.revision, state.hideBackground = nil, nil, false
    local restored = RestoreBorder(health, state)
    if not PaintDim(health, state) then restored = false end
    if state.background ~= nil and not PaintBackground(health, state, false) then restored = false end
    local badge = state.badge
    if badge and RestoreBorder(badge, badges[badge], true) then
        badges[badge], state.badge = nil, nil
    elseif badge then
        restored = false
    end
    if not restored then
        DeferRestore(health)
        return
    end
    plates[health], pending[health] = nil, nil
    -- Only a completely restored border can hand its record back. Hooks
    -- continue to look up active ownership in plates, even on a pooled bar.
    state.uf, state.outline, state.levelBadge = nil, nil, nil
    state.highlightSelection, state.mouseover, state.aggro = nil, nil, nil
    if not used and next(plates) == nil then Selection.inUse = false end
end

-- Fills what one plate type's plates get from its bar settings; true while that changes plates.
local function ConfigureLook(look, bars, scope, skin)
    local side = Kinds.Side[scope]
    local nativeOff = not skin and bars.barsOverride == true
    local off = (skin or nativeOff) and Style.OutlineOff(bars, side)
    look.border = skin and bars.selectionBorder or KEEP
    look.dim = skin and bars.selectionDim or KEEP
    local alpha = skin and Style.Decor.DimAlpha(bars, scope) or 1
    look.dimAlpha = (look.dim ~= KEEP or alpha ~= 1) and alpha or nil
    look.nativeOff, look.off, look.hideAll = nativeOff, off, bars.hideHealthBarBorders == true
    look.plan = skin and Style.CompileHighlights(bars, nil, off) or nil
    look.aggro = side == "enemy" and bars.enemy == true and look.plan and look.plan.aggro and true or false
    look.hideBackground = skin and bars[side] and Style.HideNativeOutline(bars, side)
    -- Profiles saved before these settings existed have no colors yet.
    look.targetRGB = { NS.RGB(bars.selectionTargetColor or "ffffff") }
    look.focusRGB = { NS.RGB(bars.selectionFocusColor or "ff66ff") }
    look.active = look.border ~= KEEP or look.dimAlpha ~= nil or look.plan ~= nil
    return look.active or look.hideAll or off or look.hideBackground
end

-- settings: the bar settings of each plate type (Skin.lua Refresh).
function Selection.Configure(settings, healthEvents)
    used, mouseoverUsed, Selection.aggroEnabled = false, false, healthEvents == true
    for _, scope in ipairs(Kinds.List) do
        local look = looks[scope]
        if ConfigureLook(look, settings[scope], scope, Kinds.Skinned[scope]) then used = true end
        Selection.highlights[scope] = look.plan ~= nil
        mouseoverUsed = mouseoverUsed or look.plan ~= nil and look.plan.mouseover and true or false
        Selection.aggroEnabled = Selection.aggroEnabled or look.aggro
    end
    Selection.inUse = used or next(plates) ~= nil
    revision = revision + 1
end

-- A host switch change matters only to a styled hostile type that follows it.
function Selection.SharedAggroChanged()
    for _, scope in ipairs(Kinds.List) do
        local view = Kinds.Views[scope]
        if Kinds.Side[scope] == "enemy" and Kinds.Skinned[scope] and view.enemy and not view.highlightAggroOverride
            and not looks[scope].off and looks[scope].aggro ~= Style.AggroHighlightEnabled(view) then return true end
    end
    return false
end

-- A plate pass (Skin.lua Paint, only while inUse) on a health bar it already
-- checked: styled is false for a plate whose side the skin leaves alone.
function Selection.Apply(health, styled, uf, scope, outline, size, color)
    local state = plates[health]
    local look = looks[scope]
    local sideBackground = look and look.hideBackground
    local off = look and (look.hideAll or (styled or look.nativeOff) and look.off)
    local customBackground = private.Textures.HasHealthBackground(uf)
    local hideBackground = not customBackground and (off or styled and sideBackground)
    if not off and not (styled and (look.active or hideBackground)) then
        if state then Restore(health, state) end
        return
    end
    if not state then
        state = plateRecords[health]
        if not state then state = {} plateRecords[health] = state end
        plates[health] = state
    end
    state.look = look
    pending[health] = nil
    state.outline, state.outlineSize, state.outlineColor = outline, size, color
    -- A unit can change faction on an existing plate without a profile refresh.
    state.hideBackground = hideBackground
    if (hideBackground == true) ~= (state.background ~= nil) then
        if not PaintBackground(health, state, hideBackground) then RetryPlate(uf) end
    end
    local outlinePainted
    if state.revision ~= revision or state.styled ~= styled or state.scope ~= scope then
        state.styled, state.uf, state.scope = styled, uf, scope
        state.mode = off and HIDE or look.border
        state.levelBadge = NS.Client.isForever and uf and uf.PlayerLevelDiffFrame
        local plan = look.plan
        local highlight = styled and outline ~= nil and plan ~= nil
        if state.highlight and not highlight and outline then
            Style.PaintBorder(outline, health, off and 0 or size, color)
        end
        state.highlight = highlight
        if state.mode == CUSTOM or look.dimAlpha == 0 or state.highlight and
            (plan.target or plan.focus or plan.hideTarget or plan.mouseover and plan.mouseoverHideTarget) then Hook(health) end
        if state.highlight then
            state.mouseover = plan.mouseover and uf and private.Mouseover.IsHovered(uf)
            state.aggro = look.aggro and uf and ReadAggro(uf.unit)
            PaintOutline(health, state, true)
            outlinePainted = true
        else
            state.highlightSelection = nil
        end
        local painted = Paint(health, state)
        local badge = PaintBadge(state, state.levelBadge)
        state.revision = painted and badge and revision or nil
        if not state.revision then RetryPlate(uf) end
    end
    if state.highlight and not outlinePainted then PaintOutline(health, state) end
end

function Selection.Restore(health)
    local state = health and plates[health]
    if state then
        if state.highlight then Style.PaintBorder(state.outline, nil, 0) end
        Restore(health, state)
    end
end

function Selection.RestoreAll()
    for health, state in pairs(plates) do
        if Safe(health) then
            Selection.Restore(health)
        else
            if state.badge then badges[state.badge] = nil end
            plates[health], pending[health], plateRecords[health] = nil, nil, nil
        end
    end
end
