local _, private = ...
local NS = private.NS
local IsSecret = NS.IsSecret
local Style, Kinds = NS.NameplateStyle, NS.NameplateKinds
local LOOK_BLIZZARD = private.Mode.LOOK_BLIZZARD
local Prefix, PlateScope = private.PlatePrefix, private.PlateScope
-- UPDATE_MOUSEOVER_UNIT handles entry and switches immediately. Leaving the
-- last unit can be silent, so active hover shares the name-only pointer tick.
-- Only the plate losing the mouse and the one gaining it repaint.
local Hover = {}
private.Mouseover = Hover
local M
local IN_COMBAT = { inCombat = true }
local highlights = setmetatable({}, { __mode = "k" })
local textures, glows = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
-- The unit frame highlighted now, and the highlight settings of its plate type.
local hovered, hoveredLook, hoveredPlate, hoveredNameOnly
local markers = setmetatable({}, { __mode = "k" })
Hover.listening = false
-- By plate type: the text visibility plans, and the highlight and outline switches with the highlight color.
local plans, looks = {}, {}
local plates = setmetatable({}, { __mode = "k" })
local animations = setmetatable({}, { __mode = "k" })
local spareText = setmetatable({}, { __mode = "k" })
local spareRegions = setmetatable({}, { __mode = "k" })
local visibilityActive = false
local opacity = setmetatable({}, { __mode = "k" })
local ALWAYS = {}
local pointerNames = setmetatable({}, { __mode = "k" })
local textHovered, pointerTicker
local POINTER_INTERVAL = 0.05
local X = NS.NameplateExtensions

function Hover.Bind(module) M = module end
function Hover.IsHovered(uf) return hovered == uf end

local function Safe(frame)
    return not IsSecret(frame) and frame and not NS.Safety.IsForbidden(frame)
end

local function HealthBar(uf)
    local container = uf.HealthBarsContainer
    local health = not IsSecret(container) and container and container.healthBar
    if Safe(health) then return health end
end

local function Hide(uf)
    if Hover.retry == uf then Hover.retry = nil end
    local health = HealthBar(uf)
    local texture = health and highlights[health]
    if texture then texture:Hide() end
    local marker = health and markers[health]
    if marker then marker:Hide() end
    if health and textures[health] then textures[health]:Hide() end
    if health and glows[health] then Style.Decor.MouseGlow(glows[health], health) end
end

local function Acquire(uf, health, cache, key, create)
    local texture = cache[health]
    if texture then return texture end
    local slanted = private.SlantedHealth
    if slanted then texture = slanted.AcquireOverlay(uf, health, key, create) else texture = create(health) end
    -- A blocked mask defers both the overlay and its first visible paint.
    if texture then cache[health] = texture else Hover.retry = uf end
    return texture
end

local function NameOnly(uf, look)
    if not look or not (look.effects or look.marker) then return end
    local names = private.FriendlyNames
    return names and (names.plain[uf] or names.IsNameOnly(uf)) or nil
end

local function Writable(region)
    if not Safe(region) then return false end
    local allowed = region:CanBeAccessedInContext()
    return NS.Public(allowed) and allowed == true
end

local function Show(uf, look)
    local health = HealthBar(uf)
    if not health then return end
    if look.texture or look.glow then
        if NS.InCombat() and (not private.Geometry.CombatWritable(uf) or not private.Geometry.CombatWritable(health)) then
            Hover.retry = uf
            -- A previously created wash can still be writable when its owner cannot accept new effects.
            if not look.highlight or not Writable(highlights[health]) then return end
        else
            if look.texture then
                local overlay = Acquire(uf, health, textures, "mouseTexture", Style.Decor.CreateMouseTexture)
                if overlay then Style.Decor.PaintMouseTexture(overlay, look.texture, look.tint, look.opacity) end
            end
            if look.glow then glows[health] = Style.Decor.MouseGlow(glows[health], health, look.glow) end
        end
    end
    if not look.highlight then return end
    local texture = Acquire(uf, health, highlights, "mouseHighlight", Style.CreateHighlight)
    if not texture then return end
    local color = look.color
    if texture._npAlpha ~= look.alpha then
        texture:SetAlpha(look.alpha)
        texture._npAlpha = look.alpha
    end
    if texture._npColor ~= color or texture._npBrightness ~= look.brightness then
        Style.PaintHighlight(texture, color, look.brightness)
        texture._npColor, texture._npBrightness = color, look.brightness
    end
    X.SetHealthLayer(texture, "hover", look.layer)
    texture:Show()
end

-- Whether the skin styles this plate's side.
local function Styled(uf)
    local prefix = Safe(uf) and Prefix(uf)
    return prefix and M.config[prefix] and (not private.IsSkinSuppressed or not private.IsSkinSuppressed(uf))
end

local function SetWritableAlpha(region, record, target, duration)
    local current = record.alpha
    if record.running then
        if duration > 0 and target == record.target then return true end
        current = record.from + (record.target - record.from) * record.animation:GetProgress()
        record.group:Stop()
        record.running = nil
        region:SetAlpha(current)
        record.alpha = current
    end
    if current == target then return true end
    if duration == 0 then
        region:SetAlpha(target)
        record.alpha = target
        return true
    end
    if not record.group then
        if NS.InCombat() then return Writable(region) and SetWritableAlpha(region, record, target, 0) end
        local cached = animations[region]
        if not cached then
            local group = region:CreateAnimationGroup()
            group:SetToFinalAlpha(true)
            cached = { group = group, animation = group:CreateAnimation("Alpha") }
            group:SetScript("OnFinished", function()
                local live = cached.record
                if live then live.alpha, live.running = live.target, nil end
            end)
            animations[region] = cached
        end
        cached.record = record
        record.group, record.animation = cached.group, cached.animation
    end
    record.from, record.target, record.running = current, target, true
    record.animation:SetFromAlpha(current)
    record.animation:SetToAlpha(target)
    record.animation:SetDuration(duration)
    record.group:Play()
    return true
end

local function ReleaseText(records, region)
    local record = records[region]
    records[region] = nil
    local cached = animations[region]
    if cached then cached.record = nil end
    -- Numeric animation endpoints are used only while running. Keep no
    -- references to a previous rule, animation or denied write on reuse.
    record.rule, record.previousRule, record.group, record.animation = nil, nil, nil, nil
    record.previousMultiplier, record.retry, record.running = nil, nil, nil
    spareText[region] = record
end

local function RetryText(uf, region, record)
    record.retry = true
    if uf and NS.InCombat() and region == private.Power.TextRegion(uf) then M.pendingPlates[uf] = true end
end

local function RestoreText(records, region, record, uf)
    if not record.original then return ReleaseText(records, region) end
    record.rule, record.multiplier = nil, nil
    if not Writable(region) or not SetWritableAlpha(region, record, record.original, 0) then
        return RetryText(uf, region, record)
    end
    ReleaseText(records, region)
end

local function ReadAlpha(region)
    local alpha = region:GetAlpha()
    if NS.Finite(alpha) then return alpha end
end

local function RevealText(uf, region, record, over, instant)
    local writable = Writable(region)
    if writable and not record.original then
        local alpha = ReadAlpha(region)
        record.original, record.alpha = alpha, alpha
        writable = alpha ~= nil
    end
    if not writable then return RetryText(uf, region, record) end
    local rule = record.rule
    local target = (rule.hidden or rule.mouse and not over) and 0 or record.original * (record.multiplier or 1)
    local duration = not instant and rule.mouse and (over and rule.fadeIn or rule.fadeOut) or 0
    record.retry = not SetWritableAlpha(region, record, target, duration)
end

local function Reveal(uf, over, instant)
    local records = plates[uf]
    if not records then return end
    for region, record in pairs(records) do
        if record.rule then
            RevealText(uf, region, record, over, instant)
        else
            RestoreText(records, region, record, uf)
        end
    end
    if not next(records) then plates[uf], spareRegions[uf] = nil, records end
end

local function SetTextHovered(uf)
    if textHovered == uf then return end
    if textHovered then Reveal(textHovered, false) end
    textHovered = uf
    if uf then Reveal(uf, true) end
end

local PointerTick, UpdateHover
local function SyncPointerTicker()
    if hovered or next(pointerNames) then
        if not pointerTicker then pointerTicker = M.context:Ticker(POINTER_INTERVAL, PointerTick) end
    elseif pointerTicker then
        pointerTicker:Cancel()
        pointerTicker = nil
    end
end

local function StopTrackingName(uf)
    pointerNames[uf] = nil
    if textHovered == uf and hovered ~= uf then SetTextHovered(nil) end
    if hoveredLook and not hoveredLook.watch and not next(pointerNames) then return UpdateHover(nil) end
    SyncPointerTicker()
end

-- The group-only filter takes ownership of the name's native alpha first.
function Hover.ReleaseName(uf, label)
    local records = plates[uf]
    local record = records and records[label]
    if not record then return true end
    if not Writable(label) or not SetWritableAlpha(label, record, record.original, 0) then return false end
    ReleaseText(records, label)
    if pointerNames[uf] then StopTrackingName(uf) end
    return true
end

local function NameUnderPointer(uf, label)
    if not Safe(uf) or not Writable(label) then return false end
    -- Access to alpha does not grant frame measurement on native nameplates.
    local restricted = label:IsAnchoringRestricted()
    if not NS.Public(restricted) or restricted ~= false then return false end
    local visible = label:IsVisible()
    if not NS.Public(visible) or visible ~= true then return false end
    local over = label:IsMouseOver()
    return NS.Public(over) and over == true
end

local function MousePlate()
    local plate = C_NamePlate.GetNamePlateForUnit("mouseover")
    if not IsSecret(plate) then return plate end
end

local function TrackName(uf, label)
    pointerNames[uf] = label
    if pointerTicker then return end
    SyncPointerTicker()
    -- The first label can appear underneath a stationary native unit.
    UpdateHover(MousePlate())
end

PointerTick = function()
    if hovered then
        local plate = MousePlate()
        if plate == hoveredPlate then return end
        UpdateHover(plate)
        if hovered or not pointerTicker then return end
    end
    -- Blizzard removes the hit-test area of name-only plates. Check only
    -- managed friendly name labels, without taking mouse focus or clicks.
    local mouselook = IsMouselooking()
    if NS.Public(mouselook) and mouselook then return SetTextHovered(nil) end
    local current = textHovered and pointerNames[textHovered]
    local hit = current and NameUnderPointer(textHovered, current) and textHovered or nil
    if not hit then
        for uf, label in pairs(pointerNames) do
            if uf ~= textHovered and NameUnderPointer(uf, label) then
                hit = uf
                break
            end
        end
    end
    if not hit then return SetTextHovered(nil) end
    local foci = GetMouseFoci()
    local focus = foci and foci[1]
    if NS.Public(focus) and (not focus or focus == WorldFrame) then return SetTextHovered(hit) end
    SetTextHovered(nil)
end

local function Claim(records, region, rule, multiplier, ownedPower)
    if not rule and (not multiplier or multiplier == 1) then return end
    if ownedPower then
        if not region then return end
    elseif not Writable(region) then
        return
    end
    local record = records[region]
    if not record then
        -- Keep the owned label's rule even when its first alpha read must wait.
        local alpha
        if not ownedPower then
            alpha = ReadAlpha(region)
            if not alpha then return end
        end
        record = spareText[region] or {}
        record.original, record.alpha = alpha, alpha
        records[region], spareText[region] = record, nil
    end
    record.rule, record.multiplier = rule or ALWAYS, multiplier
    return record
end

-- Resource events can bind or retire just this label while other text is fading.
function Hover.PowerChanged(uf, region, scope)
    local records = plates[uf]
    if scope then
        local plan, fade = plans[scope], opacity[uf]
        local rule, multiplier = plan and plan.power, fade and fade.power
        if rule or multiplier and multiplier ~= 1 then
            records = records or spareRegions[uf] or {}
            plates[uf], spareRegions[uf] = records, nil
            local record = Claim(records, region, rule, multiplier, true)
            return RevealText(uf, region, record, textHovered == uf, true)
        end
    end
    -- A new plate type without a rule can still owe the previous type's alpha.
    local record = records and records[region]
    if not record then return end
    RestoreText(records, region, record, scope and uf)
    if not next(records) then plates[uf], spareRegions[uf] = nil, records end
end

function Hover.Apply(uf, health, prefix, styled)
    local records, fade = plates[uf], styled and opacity[uf]
    if not visibilityActive and not records and not fade then return end
    local plan = styled and plans[PlateScope(uf)]
    if not plan and not fade and not records then return end
    if records then
        for _, record in pairs(records) do
            record.previousRule, record.rule = record.rule, nil
            record.previousMultiplier, record.multiplier = record.multiplier, nil
        end
    end
    local label
    if plan or fade then
        plan = plan or ALWAYS
        records = records or spareRegions[uf] or {}
        plates[uf], spareRegions[uf] = records, nil
        local text = fade and fade.text
        if not M.friendlyNames[uf.name] and (plan.name or fade and fade.name ~= 1) then
            label = uf.name
            Claim(records, label, plan.name, fade and fade.name)
        end
        Claim(records, health.Text, plan.hp, text)
        Claim(records, health.LeftText, plan.hp, text)
        Claim(records, health.RightText, plan.hp, text)
        if plan.power or fade and fade.power then
            Claim(records, private.Power.TextRegion(uf), plan.power, fade and fade.power, true)
        end
    end
    local changed = false
    for _, record in pairs(records) do
        changed = changed or record.previousRule ~= record.rule or record.previousMultiplier ~= record.multiplier or record.retry
        record.previousRule, record.previousMultiplier = nil, nil
    end
    if changed then Reveal(uf, textHovered == uf, true) end
    if prefix == "friendly" and plan and plan.name and plan.name.mouse then
        local record = label and records[label]
        local onlyName = uf.showOnlyName
        local needsPointer = not NS.Public(onlyName) or onlyName ~= false
        if record and record.rule == plan.name and needsPointer then
            if pointerNames[uf] ~= label then TrackName(uf, label) end
        elseif pointerNames[uf] then
            StopTrackingName(uf)
        end
    elseif pointerNames[uf] then
        StopTrackingName(uf)
    end
    if not next(records) then plates[uf], spareRegions[uf] = nil, records end
    if not visibilityActive and not next(plates) then Hover.textInUse = false end
end

function Hover.SyncPointer(uf)
    local records = plates[uf]
    local label = records and uf.name
    local record = label and records[label]
    local plan = record and plans[PlateScope(uf)]
    if Prefix(uf) == "friendly" and plan and plan.name and plan.name.mouse and record.rule == plan.name then
        local onlyName = uf.showOnlyName
        if not NS.Public(onlyName) or onlyName ~= false then
            if pointerNames[uf] ~= label then TrackName(uf, label) end
            return
        end
    end
    if pointerNames[uf] then StopTrackingName(uf) end
end

function Hover.SetOpacity(uf, health, prefix, text, power, cast, force)
    if not Safe(uf) or not Safe(health) then return end
    local current = opacity[uf]
    local name = text and text * cast
    if not text or text == 1 and power == 1 and name == 1 then
        if not current then
            if force then Hover.Apply(uf, health, prefix, true) end
            return
        end
        opacity[uf] = nil
    elseif current then
        if current.text == text and current.power == power and current.name == name and not force then return end
        current.text, current.power, current.name = text, power, name
    else
        opacity[uf] = { text = text, power = power, name = name }
    end
    Hover.Apply(uf, health, prefix, true)
    if opacity[uf] then Hover.textInUse = true end
end

local function PaintMarker(target)
    if not Safe(hovered) then return end
    local health = HealthBar(hovered)
    if not health then return end
    local marker = hoveredLook.marker
    if marker.mouseoverExcludeTarget and target == hovered then marker = nil end
    local icon = markers[health]
    if not marker or not icon or icon._markerView ~= marker or not icon:IsShown() then
        markers[health] = Style.Decor.HoverMarker(icon, health, marker)
    end
end

function Hover.TargetChanged(target)
    if hoveredLook and not hoveredNameOnly and hoveredLook.marker and hoveredLook.marker.mouseoverExcludeTarget then PaintMarker(target) end
end

UpdateHover = function(plate)
    local current = Safe(plate) and plate.UnitFrame
    if IsSecret(current) or not Styled(current) then current = nil end
    local currentLook = current and looks[PlateScope(current)]
    -- A native unit takes priority over a name-only label underneath it.
    -- Otherwise a type without hover effects must not claim the pointer.
    if currentLook and not currentLook.watch and not next(pointerNames) then current, currentLook = nil, nil end
    -- Neutral plates can reveal or hide their bar in combat without changing unit or look.
    local nameOnly = NameOnly(current, currentLook)
    if current == hovered and currentLook == hoveredLook and nameOnly == hoveredNameOnly then
        hoveredPlate = current and plate
        return
    end
    if hovered then
        if hoveredLook.effects or hoveredLook.marker then Hide(hovered) end
        local look = looks[PlateScope(hovered)]
        if hoveredLook.outline or look and look.outline then private.Selection.HighlightMouseover(hovered, false) end
    end
    local previous = hovered
    hovered, hoveredPlate = current, current and plate
    hoveredLook, hoveredNameOnly = currentLook, nameOnly
    SyncPointerTicker()
    if previous and previous ~= current then private.EasyFeatures.Hover(previous) end
    if current then private.EasyFeatures.Hover(current) end
    if current and not nameOnly then
        if hoveredLook.marker then
            local target = hoveredLook.marker.mouseoverExcludeTarget and C_NamePlate.GetNamePlateForUnit("target")
            PaintMarker(Safe(target) and target.UnitFrame)
        end
        if hoveredLook.effects then Show(current, hoveredLook) end
        if hoveredLook.outline then private.Selection.HighlightMouseover(current, true) end
    end
    SetTextHovered(current)
end

local function OnMouseover()
    UpdateHover(MousePlate())
end

function Hover.SyncUnit(uf)
    if Hover.listening and (not hovered or hovered == uf) then OnMouseover() end
end

function Hover.RetryEffects()
    local uf = Hover.retry
    Hover.retry = nil
    if uf and hovered == uf and Safe(uf) and MousePlate() == hoveredPlate and not NameOnly(uf, hoveredLook) then Show(uf, hoveredLook) end
end

local function Clear()
    if hovered then
        Hide(hovered)
        local look = looks[PlateScope(hovered)]
        if hoveredLook.outline or look and look.outline then private.Selection.HighlightMouseover(hovered, false) end
    end
    hovered, hoveredLook, hoveredPlate, hoveredNameOnly = nil, nil, nil, nil
    SyncPointerTicker()
end

local function VisibilityRule(config, key)
    local hidden = config[key .. "Visible"] == false
    if key == "enemyPowerText" and config.enemyPowerTextVisible ~= true then return end
    local mouse = config[key .. "Mouseover"] == true and not hidden
    if not hidden and not mouse then return end
    return { hidden = hidden, mouse = mouse, fadeIn = config[key .. "FadeIn"] or 0, fadeOut = config[key .. "FadeOut"] or 0 }
end

-- Each plate type reads its own settings view; its side (enemy, friendly) prefixes the text settings.
local function TextPlans()
    visibilityActive = false
    for _, scope in ipairs(Kinds.List) do
        local config, side = Kinds.Views[scope], Kinds.Side[scope]
        local name, hp, power
        if config.look ~= LOOK_BLIZZARD and config[side] then
            name, hp = VisibilityRule(config, side .. "Name"), VisibilityRule(config, side .. "HealthText")
            if side == "enemy" then power = VisibilityRule(config, "enemyPowerText") end
        end
        plans[scope] = (name or hp or power) and { name = name, hp = hp, power = power } or nil
        visibilityActive = visibilityActive or plans[scope] ~= nil
    end
end

local function Mouse(plan)
    return plan and (plan.name and plan.name.mouse or plan.hp and plan.hp.mouse or plan.power and plan.power.mouse)
end

local function SyncAfterRefresh()
    if Hover.listening then OnMouseover() end
    if not hovered and textHovered and not pointerNames[textHovered] then SetTextHovered(nil) end
end

-- Settings changed (Skin.lua Refresh): the event follows the setting, and
-- the plate under the mouse takes the new color or loses its highlight.
function Hover.Configure(hasPatterns)
    TextPlans()
    Hover.textInUse = visibilityActive or next(plates) ~= nil
    local on = hasPatterns
    for _, scope in ipairs(Kinds.List) do
        local view = Kinds.Views[scope]
        local look = looks[scope] or {}
        looks[scope] = look
        look.layer = X.HealthLayers(Kinds.Side[scope] == "enemy" and view).hover
        local styled = view.look ~= LOOK_BLIZZARD
        local bars = M.barSettings and M.barSettings[scope] or view
        look.highlight = styled and view.mouseoverHighlight == true
        look.outline = styled and bars.highlightMouseover == true
        look.color = view.mouseoverHighlightColor or "ffffff"
        look.alpha = (view[scope .. "FadeHealth"] or 100) / 100
        look.brightness = view.mouseoverHighlightAlpha
        look.texture = styled and Style.Decor.MouseTexturePath(view, NS.ResolveTexture)
        look.tint = view.mouseoverTextureColor or "ffffff"
        look.opacity = (view.mouseoverTextureAlpha or 35) / 100 * look.alpha
        look.glow = styled and view.mouseoverGlow and view
        look.effects = look.highlight or look.glow or look.texture
        look.marker = nil
        if styled and view.mouseoverMarkerEnabled then
            look.marker = { mouseoverMarkerStyle = view.mouseoverMarkerStyle, mouseoverMarkerSize = view.mouseoverMarkerSize,
                mouseoverMarkerPosition = view.mouseoverMarkerPosition, mouseoverMarkerColor = view.mouseoverMarkerColor,
                mouseoverExcludeTarget = view.mouseoverExcludeTarget }
        end
        look.watch = hasPatterns or look.effects or look.outline or look.marker or Mouse(plans[scope])
        on = on or look.watch
    end
    if on and not Hover.listening then
        M.context:Event("UPDATE_MOUSEOVER_UNIT", OnMouseover, IN_COMBAT)
        Hover.listening = true
    elseif not on and Hover.listening then
        M.context:RemoveEvent("UPDATE_MOUSEOVER_UNIT")
        Hover.listening = false
    end
    Clear()
    -- A refresh can turn a name-only plate back into a bar. Read its final state after the plate pass.
    if on or textHovered then return SyncAfterRefresh end
end

-- A plate that leaves (Skin.lua RestorePlate) takes its highlight along.
function Hover.Restore(uf)
    opacity[uf] = nil
    if textHovered == uf then textHovered = nil end
    if pointerNames[uf] then StopTrackingName(uf) end
    if Safe(uf) then Hide(uf) end
    local records = plates[uf]
    if records then
        for region, record in pairs(records) do
            RestoreText(records, region, record)
        end
        if not next(records) then plates[uf], spareRegions[uf] = nil, records end
    end
    if hovered == uf then
        hovered, hoveredLook, hoveredPlate, hoveredNameOnly = nil, nil, nil, nil
        SyncPointerTicker()
    end
end

function Hover.Disable()
    Clear()
    textHovered = nil
    for uf in pairs(plates) do Hover.Restore(uf) end
    Hover.listening, visibilityActive = false, false
    for _, look in pairs(looks) do look.highlight, look.outline = false, false end
    Hover.textInUse = next(plates) ~= nil
end
