local _, P = ...
local NS, S = P.NS, P.Suite
local E = {}
P.ExtensionEffects = E

local HealthAlpha = NS.Client and NS.Client.HealthAlpha
local function NameOnly(state)
    local names = P.FriendlyNames
    return names and names.nameOnlyEnabled and names.IsNameOnly(state.uf)
end

local function Pulse(region)
    local group = region:CreateAnimationGroup()
    local animation = group:CreateAnimation("Alpha")
    animation:SetFromAlpha(.3)
    animation:SetToAlpha(1)
    animation:SetDuration(.5)
    group:SetLooping("BOUNCE")
    return group
end

function E.Configure(plan)
    if not plan.enabled then return end
    if plan.focusReminder then plan.focusR, plan.focusG, plan.focusB = S.RGB(plan.focusColor) end
    if not plan.execute and not plan.interrupt then return end
    for _, scope in ipairs(NS.NameplateExtensions.OpacityScopes) do
        local side = plan[scope]
        if side.execute then
            local curve = C_CurveUtil.CreateCurve()
            curve:SetType(Enum.LuaCurveType.Step)
            curve:AddPoint(0, 0)
            curve:AddPoint(.000001, side.executeAlpha)
            curve:AddPoint(side.executeAt + .000001, 0)
            curve:AddPoint(1, 0)
            side.executeCurve = curve
        end
        if side.interrupt then side.interruptR, side.interruptG, side.interruptB = S.RGB(side.interruptColor) end
    end
end

local function ExecuteVisual(state)
    local visual = state.executeVisual
    if visual then return visual end
    local gate = CreateFrame("Frame", nil, state.uf)
    gate:SetAllPoints(state.health)
    gate:EnableMouse(false)
    local pulse = CreateFrame("Frame", nil, gate)
    pulse:SetAllPoints(gate)
    pulse:EnableMouse(false)
    visual = { gate = gate, pulse = pulse, border = NS.NameplateStyle.CreateBorder(pulse), animation = Pulse(pulse) }
    state.executeVisual = visual
    return visual
end

function E.Execute(state)
    local side, visual = state.plan[state.scope], state.executeVisual
    if not side.executeCurve or state.visible == false or NameOnly(state) then
        if visual then
            if visual.playing ~= false then visual.animation:Stop() visual.playing = false end
            if visual.shown ~= false then visual.gate:Hide() visual.shown = false end
        end
        return
    end
    visual = visual or ExecuteVisual(state)
    if visual.plan ~= side then
        NS.NameplateStyle.PaintBorder(visual.border, state.health, 2, side.executeColor)
        visual.plan = side
    end
    -- Restricted health is transformed and consumed entirely in native code.
    -- Lua never tests restricted alpha or runs a health-driven update script.
    local alpha = (HealthAlpha or UnitHealthPercent)(state.unit, false, side.executeCurve)
    local finite = S.Finite(alpha)
    if finite and alpha <= 0 then
        if visual.playing ~= false then visual.animation:Stop() visual.playing = false end
        if visual.shown ~= false then visual.gate:Hide() visual.shown = false end
        return
    end
    if not finite or visual.alpha ~= alpha then
        visual.gate:SetAlpha(alpha)
        visual.alpha = finite and alpha or nil
    end
    if visual.shown ~= true then visual.gate:Show() visual.shown = true end
    if visual.playing ~= true then
        visual.animation:Play()
        visual.playing = true
    end
end

local function InterruptVisual(state)
    if state.interruptVisual then return state.interruptVisual end
    if not state.cast then return end
    local frame = CreateFrame("Frame", nil, state.uf)
    frame:SetAllPoints(state.cast)
    frame:EnableMouse(false)
    local level = state.cast:GetFrameLevel()
    if S.Finite(level) then frame:SetFrameLevel(level + 15) end
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(frame)
    local text = frame:CreateFontString(nil, "OVERLAY", "SystemFont_NamePlateCastBar")
    text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    text:SetTextColor(1, 1, 1)
    local visual = { frame = frame, fill = fill, text = text, animation = Pulse(fill) }
    state.interruptVisual = visual
    return visual
end

function E.Interrupt(state, guid)
    local side = state.plan[state.scope]
    if not side.interrupt or NameOnly(state) then return end
    local shared = side.interruptShared and state.owner.castbarStyle[state.scope]
    local duration = shared and shared.interruptDuration or side.interruptDuration
    if duration <= 0 then return E.EndInterrupt(state) end
    local visual = InterruptVisual(state)
    if not visual then return end
    if shared and shared.interruptR ~= nil then
        visual.fill:SetColorTexture(shared.interruptR, shared.interruptG, shared.interruptB)
    elseif side.interruptR ~= nil then
        visual.fill:SetColorTexture(side.interruptR, side.interruptG, side.interruptB)
    else
        visual.fill:SetColorTexture(S.RGB(side.interruptColor))
    end
    P.Text.Label(visual.text, state.scope)
    if visual.textColor ~= side.interruptTextColor then
        visual.text:SetTextColor(S.RGB(side.interruptTextColor))
        visual.textColor = side.interruptTextColor
    end
    visual.text:SetText(NS.Text("Interrupted"))
    if side.interruptWho and (NS.IsSecret(guid) or type(guid) == "string" and guid ~= "") then
        -- UnitNameFromGUID explicitly allows tainted callers with secret
        -- arguments. The returned name goes straight into a native text sink.
        local name = UnitNameFromGUID(guid)
        if NS.IsSecret(name) or type(name) == "string" and name ~= "" then
            visual.text:SetFormattedText(NS.Text("Interrupted by %s"), name)
        end
    end
    if side.interruptFlash then visual.animation:Play() else visual.animation:Stop() end
    visual.frame:SetAlpha(1)
    visual.frame:Show()
    visual.active = true
    P.CastAppearance.ShakeFeedback(state.cast, visual.frame)
    state.interruptUntil = GetTime() + duration
end

function E.EndInterrupt(state)
    local visual = state.interruptVisual
    if not state.interruptUntil and (not visual or not visual.active) then return end
    P.CastAppearance.StopFeedback(state.cast)
    if visual then
        visual.animation:Stop()
        if P.ExtensionLayout.Mutable(state, visual.frame) then
            visual.frame:Hide()
            visual.active = false
        else
            visual.frame:SetAlpha(0)
        end
    end
    state.interruptUntil = nil
end

function E.Relevant(state)
    if not state.plan.focusReminder or state.kind ~= "enemyNpc" then return false end
    local facts = state.owner.facts and state.owner.facts[state.health]
    local kind = facts and facts.kind
    if not kind then
        local classification = UnitClassification(state.unit)
        if NS.IsSecret(classification) then return false end
        kind = P.Roles.Classify(state.unit, classification)
    end
    return kind == "Caster" or kind == "Miniboss"
end

function E.Reminder(state, wanted)
    local show = wanted and not NameOnly(state) or false
    local label = state.focusLabel
    if show then
        if not label then
            label = state.uf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("BOTTOM", state.uf.name, "TOP", 0, 14)
            label:SetText(NS.Text("Set a hostile focus"))
            state.focusLabel = label
        end
        P.Text.Label(label, state.scope)
        local color = state.plan.focusColor
        if state.focusColor ~= color then
            if state.plan.focusR ~= nil then
                label:SetTextColor(state.plan.focusR, state.plan.focusG, state.plan.focusB)
            else
                label:SetTextColor(S.RGB(color))
            end
            state.focusColor = color
        end
        if state.focusShown ~= true then label:Show() state.focusShown = true end
    elseif label and state.focusShown ~= false then
        label:Hide()
        state.focusShown = false
    end
end

function E.Range(state, target)
    local show = target and state.interaction and state.interaction.range and state.interaction.rangeText
        and not NameOnly(state) or false
    local label = state.rangeLabel
    if show then
        if not label then
            label = state.uf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            label:SetPoint("TOP", state.health, "BOTTOM", 0, -14)
            state.rangeLabel = label
        end
        P.Text.Label(label, state.scope)
        local color = state.interaction.rangeTextColor
        if label.rangeColor ~= color then
            if color ~= "" then label:SetTextColor(S.RGB(color))
            elseif label.rangeColor then label:SetTextColor(NS.NameplateExtensions.RangeTextRGB()) end
            label.rangeColor = color
        end
        local key = state.range or 3
        if state.rangeTextKey ~= key then
            label:SetText(NS.Text(NS.NameplateExtensions.RangeLabels[key]))
            state.rangeTextKey = key
        end
        if state.rangeShown ~= true then label:Show() state.rangeShown = true end
    elseif label and state.rangeShown ~= false then
        label:Hide()
        state.rangeShown = false
    end
end

local FACTION_RETAIL = { Horde = "UI-HUD-UnitFrame-Player-PVP-HordeIcon", Alliance = "UI-HUD-UnitFrame-Player-PVP-AllianceIcon" }
local FACTION_FOREVER = { Horde = "UI-HUD-UnitFrame-SmallCircle-Horde", Alliance = "UI-HUD-UnitFrame-SmallCircle-Alliance" }

local function IdentityIcon(state, key, atlas, index, name, x)
    local icon = state[key]
    if not atlas then
        if icon and icon.shown ~= false then icon.region:Hide() icon.shown = false end
        return
    end
    if not icon then
        icon = { region = state.uf:CreateTexture(nil, "OVERLAY") }
        state[key] = icon
    end
    local side = state.plan[state.scope]
    local region, size, y = icon.region, side.identitySize, side.identityY
    if icon.atlas ~= atlas then
        if type(atlas) == "table" then NS.NameplateExtensions.PaintClassArt(region, atlas) else region:SetAtlas(atlas) end
        icon.atlas = atlas
    end
    if icon.size ~= size then region:SetSize(size, size) icon.size = size end
    local right = side.identityRight
    if icon.x ~= x or icon.y ~= y or icon.index ~= index or icon.sizePos ~= size or icon.right ~= right or icon.name ~= name then
        region:ClearAllPoints()
        region:SetPoint(right and "LEFT" or "RIGHT", name, right and "RIGHT" or "LEFT", x + (right and index or -index) * (size + 2), y)
        icon.right, icon.name = right, name
        icon.x, icon.y, icon.index, icon.sizePos = x, y, index, size
    end
    if icon.shown ~= true then region:Show() icon.shown = true end
end

-- The class is stable until Retire. Both callers check current identity access first.
function E.PlayerClass(state)
    if state.classToken then return state.classToken end
    local _, token = UnitClass(state.unit)
    if not NS.IsSecret(token) and type(token) == "string" and token ~= "" then
        state.classToken = token
        return token
    end
end

function E.Identity(state)
    local mode = state.plan[state.scope].identity
    if mode == 1 or (state.kind ~= "enemyPlayer" and state.kind ~= "friendlyPlayer" and state.kind ~= "friendlyName") then
        return E.HideIdentity(state)
    end
    if NameOnly(state) then mode = NS.NameplateExtensions.NameIdentity(mode) end
    local name = state.uf.name
    local classAtlas, factionAtlas
    if not P.CanAccessContext(name) then
        if NS.IsCombatLocked() then state.owner.pendingPlates[state.uf] = true end
        return E.HideIdentity(state)
    end
    if mode > 1 and not state.owner.friendlyNames[name] then
        local restricted = C_Secrets.ShouldUnitIdentityBeSecret(state.unit)
        if not NS.IsSecret(restricted) and restricted == false then
            if mode == 2 or mode >= 4 then
                classAtlas = state.classArt
                if not classAtlas or state.classMode ~= mode then
                    local class = E.PlayerClass(state)
                    if class then
                        classAtlas = NS.NameplateExtensions.ClassArt(class, mode) or GetClassAtlas(class)
                        state.classArt, state.classMode = classAtlas, mode
                    else
                        classAtlas = nil
                    end
                end
            end
            if mode == 3 or mode == 4 then
                local faction = UnitFactionGroup(state.unit)
                if not NS.IsSecret(faction) then
                    factionAtlas = (NS.Client.isForever and FACTION_FOREVER or FACTION_RETAIL)[faction]
                end
            end
        end
    end
    local side = state.plan[state.scope]
    local x = side.identityX
    if classAtlas then x = NS.NameplateExtensions.IdentityOffset(name, side.identityRight, x) end
    IdentityIcon(state, "classIcon", classAtlas, 0, name, x)
    IdentityIcon(state, "factionIcon", factionAtlas, classAtlas and 1 or 0, name, x)
end

-- A visibility change is painted by Presentation. An unchanged visible plate needs its new kind's effects once.
function E.HealthVisuals(state, kindChanged)
    local side, pulse, bar = state.plan[state.scope], state.executeVisual, state.changeBar
    if not kindChanged or side.executeCurve or pulse and pulse.shown then E.Execute(state) end
    if side.smoothHealth or bar and bar.active then E.HealthChange(state) end
end

function E.UpdateHealthChange(state, event)
    local bar = state.changeBar
    if event == "UNIT_MAXHEALTH" then return E.HealthChange(state) end
    if P.ExtensionLayout.Mutable(state, bar) then
        bar:SetValue(UnitHealth(state.unit), Enum.StatusBarInterpolation.ExponentialEaseOut)
    end
end

local function HideTrail(state)
    local bar = state.changeBar
    if bar and bar.active and P.ExtensionLayout.Mutable(state, bar) then
        bar:Hide()
        bar.active = nil
    end
end

-- A low-contrast, smoothly interpolated trace along the foot of the native
-- bar. The current value, name, prediction and threat remain Blizzard's.
function E.HealthChange(state)
    local bar, health = state.changeBar, state.health
    if not state.plan[state.scope].smoothHealth or state.visible == false or NameOnly(state) then
        return HideTrail(state)
    end
    if not P.ExtensionLayout.Mutable(state, bar or health) then return end
    if bar and bar.anchor ~= health and not P.ExtensionLayout.Mutable(state, health) then return end
    if not bar then
        bar = CreateFrame("StatusBar", nil, health)
        bar:EnableMouse(false)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar.trailFill, bar.trailAlpha = bar:GetStatusBarTexture(), 1
        bar:SetStatusBarColor(.42, .78, 1, .84)
        bar:SetHeight(2)
        state.changeBar = bar
    end
    if bar.anchor ~= health then
        if bar:GetParent() ~= health then bar:SetParent(health) end
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT")
        bar:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT")
        bar.anchor = health
    end
    local style = NS.NameplateStyle
    local shaped, direction = style.NameplateShapeSettings(NS.NameplateKinds.Views[state.scope])
    if shaped and type(direction) ~= "table" and NS.NameplateKinds.Side[state.scope] ~= "enemy" then shaped = false end
    if shaped then
        if not bar.mask then
            bar.mask = style.CreateShapeMask(bar, direction)
            bar.mask:ClearAllPoints()
        elseif bar.direction ~= direction then
            style.SetShapeMaskMedia(bar.mask, direction)
        end
        bar.mask:SetAllPoints(health)
        if not bar.masked then bar.trailFill:AddMaskTexture(bar.mask) bar.masked = true end
    elseif bar.masked then
        bar.trailFill:RemoveMaskTexture(bar.mask)
        bar.masked = nil
    end
    bar.direction = direction
    bar:SetMinMaxValues(0, UnitHealthMax(state.unit))
    bar:SetValue(UnitHealth(state.unit), Enum.StatusBarInterpolation.Immediate)
    local show = not bar.active
    bar.active = true
    P.ExtensionLayout.TrailOpacity(bar, state.layerFade and state.layerFade.health or 1)
    if show then bar:Show() end
end

function E.HideBar(state)
    HideTrail(state)
    E.EndInterrupt(state)
    local visual = state.executeVisual
    if visual then visual.animation:Stop() visual.gate:Hide() visual.playing, visual.shown = false, false end
    if state.focusLabel then state.focusLabel:Hide() state.focusShown = false end
    if state.rangeLabel then state.rangeLabel:Hide() state.rangeShown = false end
end

function E.HideIdentity(state)
    if state.classIcon and state.classIcon.shown then state.classIcon.region:Hide() state.classIcon.shown = false end
    if state.factionIcon and state.factionIcon.shown then state.factionIcon.region:Hide() state.factionIcon.shown = false end
end

function E.Hide(state)
    E.HideBar(state)
    E.HideIdentity(state)
    state.classArt, state.classMode, state.classToken = nil, nil, nil
end

local function OwnedAlpha(state, alpha)
    if state.changeBar then state.changeBar:SetAlpha(alpha) end
    if state.labels then for _, label in pairs(state.labels) do label:SetAlpha(alpha) end end
    if state.focusLabel then state.focusLabel:SetAlpha(alpha) end
    if state.rangeLabel then state.rangeLabel:SetAlpha(alpha) end
    if state.classIcon then state.classIcon.region:SetAlpha(alpha) end
    if state.factionIcon then state.factionIcon.region:SetAlpha(alpha) end
end

function E.Suspend(state)
    if state.suspended then return end
    state.suspended = true
    OwnedAlpha(state, 0)
    if state.interruptVisual then state.interruptVisual.frame:SetAlpha(0) state.interruptVisual.animation:Stop() end
    if state.executeVisual then
        state.executeVisual.gate:SetAlpha(0)
        state.executeVisual.animation:Stop()
        state.executeVisual.alpha, state.executeVisual.playing = 0, false
    end
end

function E.Resume(state)
    if not state.suspended then return end
    state.suspended = nil
    OwnedAlpha(state, 1)
    if state.interruptVisual and state.interruptUntil then state.interruptVisual.frame:SetAlpha(1) end
end
