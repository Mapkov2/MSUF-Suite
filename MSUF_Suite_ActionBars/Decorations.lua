local _, P = ...
local NS, S, AB = P.NS, P.Suite, P.ActionBars
local M = AB.M
local ENUM = AB.ENUM
local ENDCAP, BORDER_ART, ASSIST = ENUM.ENDCAP, ENUM.BORDER_ART, ENUM.ASSIST_STYLE
local PROC_PIXEL = ENUM.PROC_GLOW.PIXEL
local CanAccessFrame = NS.Safety.CanAccessFrame

-- Optional static ornaments use only small colored regions owned by Suite.
-- Nothing follows combat events, timers or the cursor. They take the
-- resolved border color of the button look (AB.style: the class color with
-- "Class-colored border"), which the style pass builds before this runs.
local ENDCAP_KEYS = {}
for _, side in ipairs({ "Left", "Right" }) do
    ENDCAP_KEYS[side] = { style = side .. "Endcap", size = side .. "EndcapSize", x = side .. "EndcapX", y = side .. "EndcapY" }
end
local function Endcap(bar, side)
    local c, keys, names = M.config, bar.key, ENDCAP_KEYS[side]
    local style = c[keys[names.style]]
    local cap = bar[names.style]
    if style == ENDCAP.NONE then
        if cap then cap:Hide() end
        return
    end
    if not cap then
        cap = S.CreateFrame("Frame", nil, bar.header)
        cap.pieces = {}
        for i = 1, 5 do cap.pieces[i] = S.CreateTexture(cap, nil, "ARTWORK") end
        bar[names.style] = cap
    end
    local size = c[keys[names.size]]
    local direction = side == "Left" and -1 or 1
    local anchor = side == "Left" and "LEFT" or "RIGHT"
    cap:SetSize(size, size)
    cap:ClearAllPoints()
    cap:SetPoint("CENTER", bar.header, anchor, direction * size * .6 + c[keys[names.x]], c[keys[names.y]])
    if style == ENDCAP.BLIZZARD or style == ENDCAP.WAYFARER then
        local paint = style == ENDCAP.WAYFARER and NS.PaintWayfarerActionBarEndcap or NS.PaintBlizzardActionBarEndcap
        paint(cap, side, size)
        cap:Show()
        return
    end
    local r, g, b = AB.style.br, AB.style.bg, AB.style.bb
    for i = 1, 5 do
        local t = cap.pieces[i]
        t:ClearAllPoints()
        t:SetColorTexture(r, g, b, 1)
        t:SetShown(i <= (style == ENDCAP.DIAMOND and 2 or 4))
        if style == ENDCAP.DIAMOND then
            t:SetSize(size * .55, i == 1 and size * .55 or size * .3)
            t:SetPoint("CENTER", cap, "CENTER", 0, 0)
            t:SetRotation(math.pi / 4)
            if i == 2 then t:SetColorTexture(.08, .08, .08, 1) end
        else
            local pair = math.floor((i - 1) / 2)
            t:SetSize(size * .55, math.max(1, size / 10))
            t:SetPoint("CENTER", cap, "CENTER", direction * pair * size * .28, i % 2 == 0 and -size * .16 or size * .16)
            t:SetRotation(direction * (i % 2 == 0 and math.pi / 4 or -math.pi / 4))
        end
    end
    cap:Show()
end

-- Page arrows click Blizzard's own page buttons (MainActionBar.xml, Retail and
-- Forever: MainActionBar.ActionBarPageNumber.UpButton/DownButton) through a
-- secure "click" action, so the page change runs untainted. They wear the
-- atlases of those buttons. An addon's secure action button runs its action
-- on the press while ActionButtonUseKeyDown is on (SecureActionButton_OnClick);
-- useOnKeyDown false makes the registered release click it.
local ARROWS = {
    { "UpButton", "ui-hud-actionbar-pageuparrow" },
    { "DownButton", "ui-hud-actionbar-pagedownarrow" },
}
local function PageArrow(arrows, pager, index)
    local target, atlas = pager[ARROWS[index][1]], ARROWS[index][2]
    local button = S.CreateFrame("Button", nil, arrows, "SecureActionButtonTemplate")
    button:SetSize(17, 14)
    button:SetPoint(index == 1 and "TOP" or "BOTTOM", arrows, index == 1 and "TOP" or "BOTTOM", 0, 0)
    button:SetAttribute("type", "click")
    button:SetAttribute("clickbutton", target)
    button:SetAttribute("useOnKeyDown", false)
    button:RegisterForClicks("AnyUp")
    button:SetNormalAtlas(atlas .. "-up")
    button:SetPushedAtlas(atlas .. "-down")
    button:SetDisabledAtlas(atlas .. "-disabled")
    button:SetHighlightAtlas(atlas .. "-mouseover")
    return button
end

-- The background border: LayoutBar creates the edges, this places them once
-- the look is built (also for a border color change, which lays out nothing).
function AB.LayoutDecorations(bar)
    if bar.backgroundEdges and M.config[bar.key.Background] then
        local style = AB.style
        S.PlaceEdges(bar.backgroundEdges, bar.background, M.config[bar.key.BackgroundBorder], style.br, style.bg, style.bb, 1)
    end
    Endcap(bar, "Left")
    Endcap(bar, "Right")
    if bar.index ~= ENUM.BAR.MAIN then return end
    local c, arrows = M.config, bar.pageArrows
    local main = AB.Frame("MainActionBar")
    if not c.pageArrows or not main then
        if arrows then arrows:Hide() end
        return
    end
    if not arrows then
        arrows = S.CreateFrame("Frame", nil, bar.header)
        arrows:SetSize(17, 34)
        arrows.buttons = {}
        for i = 1, 2 do arrows.buttons[i] = PageArrow(arrows, main.ActionBarPageNumber, i) end
        bar.pageArrows = arrows
    end
    arrows:ClearAllPoints()
    local left = c.pageArrowSide == ENUM.PAGE_ARROW_SIDE.LEFT
    arrows:SetPoint(left and "RIGHT" or "LEFT", bar.header, left and "LEFT" or "RIGHT", left and -4 or 4, 0)
    arrows:Show()
end

-- Geometry-only clipping and ornament layer. Blizzard remains the source of
-- cooldowns, pressed/current states and assisted-combat recommendations.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\Halo"
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Observe the five native layers in order on every proc. Pooled alerts and
-- the two assisted-combat layers may appear or become restricted mid-fight.
local highest, kind = math.max, type
function AB.RaiseDecoration(rec)
    local host, button = rec.edgeHost, rec.button
    if not host then return end
    local level = button:GetFrameLevel()
    local cooldown, charge, alert, highlight, rotation = level, level, level, level, level
    local child = button.cooldown
    if CanAccessFrame(child) then cooldown = child:GetFrameLevel() end
    child = button.chargeCooldown
    if CanAccessFrame(child) then charge = child:GetFrameLevel() end
    child = button.SpellActivationAlert
    if CanAccessFrame(child) then alert = child:GetFrameLevel() end
    -- CanAccessFrame only accepts tables. Never index one before checking access.
    child = button.AssistedCombatHighlightFrame
    if kind(child) == "table" and CanAccessFrame(child) then highlight = child:GetFrameLevel() end
    child = button.AssistedCombatRotationFrame
    if kind(child) == "table" and CanAccessFrame(child) then rotation = child:GetFrameLevel() end
    local target = highest(level, cooldown, charge, alert, highlight, rotation) + 5
    if rec.edgeLevel ~= target then
        rec.edgeLevel = target
        host:SetFrameLevel(target)
    end
end
function AB.DecorationHost(rec)
    if not rec.edgeHost then
        rec.edgeHost = S.CreateFrame("Frame", nil, rec.button)
        rec.edgeHost:SetAllPoints(rec.button)
        rec.edgeHost:EnableMouse(false)
    end
    AB.RaiseDecoration(rec)
    return rec.edgeHost
end
-- Button shapes: MSUF's aura icon shapes (MSUF 7.0, HostBridge.ApplyIconShape
-- with MSUF's ring and silhouette art); an older host draws only the Suite's
-- own circle, and every other shape square. Resolved once per style pass into
-- AB.style: shape (MSUF's id or RECTANGLE), round (any other shape), ring,
-- fill, legacyCircle. AB.ButtonShape is the one resolution (the refresh's
-- skin check asks for the look of that shape too); a square button asks
-- MSUF nothing. Button shape's Square takes STYLE > Shapes' shape.
function AB.ButtonShape(config)
    local shape = NS.ActionBarButtonShape(config.buttonShape)
    if shape == "RECTANGLE" then return shape end
    local ring, fill = NS.HostBridge.IconShapeArt(shape)
    if ring then return shape, ring, fill, false end
    if shape == "CIRCLE" then return shape, RING, CIRCLE, true end
    return "RECTANGLE"
end
function AB.ResolveShape(style, config)
    local shape, ring, fill, legacy = AB.ButtonShape(config)
    style.shape, style.round, style.ring, style.fill, style.legacyCircle = shape, shape ~= "RECTANGLE", ring, fill, legacy == true
end
local function Art(texture, ring)
    if ring then
        texture:SetTexture(ring)
    else
        texture:SetAtlas("UI-HUD-ActionBar-IconFrame")
    end
end
-- Shaped buttons get shaped interaction art: the ring of their shape, in the
-- interaction color, for the mouseover border (HIGHLIGHT layer of the button)
-- and the pixel proc glow (on the decoration host).
-- The ring's art is set where it is made and by the style pass (a new shape:
-- StyleDecoration), so showing a proc glow only places and shows it.
local function Ring(rec, key, owner, layer, size)
    local ring = rec[key]
    if not ring then
        ring = S.CreateTexture(owner, nil, layer, nil, 7)
        ring:SetTexture((rec.roundLook or AB.style).ring or RING)
        rec[key] = ring
    end
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", rec.button, "CENTER", 0, 0)
    ring:SetSize(size, size)
    ring:SetVertexColor(AB.style.ir, AB.style.ig, AB.style.ib, 1)
    ring:Show()
end
function AB.HoverRing(rec, size, shown)
    if shown then
        Ring(rec, "hoverRing", rec.button, "HIGHLIGHT", size)
    elseif rec.hoverRing then
        rec.hoverRing:Hide()
    end
end
function AB.GlowRing(rec, shown)
    if shown then
        Ring(rec, "glowRing", AB.DecorationHost(rec), "OVERLAY", rec.bar.size or M.config[rec.bar.key.Size])
    elseif rec.glowRing then
        rec.glowRing:Hide()
    end
end
function AB.UpdateDecorState(rec)
    local art = rec.stateArt
    if not art then return end
    local shown = rec.decorFancy and (rec.decorPushed or rec.decorChecked) or false
    if rec.stateArtShown == shown then return end
    art:SetShown(shown)
    rec.stateArtShown = shown
end
-- Masks (or unmasks) one of the button's own textures for the round shape.
local function ShapeMask(texture, rec, circle)
    if not texture then return end
    if circle then
        texture:AddMaskTexture(rec.shapeMask)
    elseif rec.shapeMask then
        texture:RemoveMaskTexture(rec.shapeMask)
    end
end
local SWIPES = { "cooldown", "chargeCooldown", "lossOfControlCooldown" }
local function PlaceArt(texture, button, extent, ring, aspectRatio)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", button, "CENTER", 0, 0)
    texture:SetSize(extent, extent * aspectRatio)
    Art(texture, ring)
end
-- An older host: the Suite's own circle mask over the button's textures.
local function LegacyCircle(rec, circle, checkButton)
    local button = rec.button
    if circle and not rec.shapeMask then
        rec.shapeMask = button:CreateMaskTexture()
        rec.shapeMask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        rec.shapeMask:SetAllPoints(button.icon)
    end
    if circle ~= (rec.circleMasked == true) then
        ShapeMask(button.icon, rec, circle)
        ShapeMask(rec.slotTexture, rec, circle)
        ShapeMask(button:GetHighlightTexture(), rec, circle)
        ShapeMask(button:GetPushedTexture(), rec, circle)
        if checkButton then ShapeMask(button:GetCheckedTexture(), rec, circle) end
        rec.circleMasked = circle
    end
end
-- MSUF's shape over every texture that shows the icon area (Blizzard's flash
-- and highlights too) and over the swipes; set in the style pass only, so it
-- looks the same in and out of combat.
local function HostShape(rec, style, checkButton)
    local button = rec.button
    if not rec.cooldowns then
        local list = {}
        for i = 1, #SWIPES do list[#list + 1] = button[SWIPES[i]] end
        rec.cooldowns = list
    end
    local checked = checkButton and button:GetCheckedTexture() or nil
    NS.HostBridge.ApplyIconShape(button, style.shape, button.icon, rec.cooldowns, button.icon, rec.slotTexture,
        button:GetHighlightTexture(), button:GetPushedTexture(), checked, button.Flash,
        button.NewActionTexture, button.SpellHighlightTexture)
    rec.hostShaped = style.round or nil
end
-- Action buttons and their flyout entries share the same masks and swipes.
function AB.StyleButtonShape(rec, style, checkButton)
    local button, circle = rec.button, style.legacyCircle
    if circle or rec.circleMasked then LegacyCircle(rec, circle, checkButton) end
    if not circle and (style.round or rec.hostShaped) then HostShape(rec, style, checkButton) end
    if not style.round or circle then
        for i = 1, #SWIPES do
            local cooldown = button[SWIPES[i]]
            if cooldown then cooldown:SetSwipeTexture(circle and CIRCLE or WHITE) end
        end
    end
end

-- Takes the Suite's shape, frame art and hover ring off a button before
-- Masque skins it (Masque.lua); the next full style pass puts them back.
local FLAT = { shape = "RECTANGLE", round = false }
function AB.ClearDecoration(rec)
    if rec.circleMasked then LegacyCircle(rec, false, true) end
    if rec.hostShaped then HostShape(rec, FLAT, true) end
    rec.decorFancy = false
    if rec.borderArt then rec.borderArt:Hide() end
    AB.UpdateDecorState(rec)
    if rec.hoverRing then rec.hoverRing:Hide() end
end

function AB.HideQuality(rec)
    if not rec.qualityShown then return end
    rec.qualityShown = nil
    rec.quality:Hide()
end

-- A crafted item's quality badge, as ActionBarActionButtonMixin:
-- UpdateProfessionQuality shows it on Retail and Forever: item actions only.
-- Native reused buttons own this overlay themselves.
function AB.SizeQuality(rec, size)
    size = math.max(8, size * .4)
    if rec.qualitySize == size then return end
    rec.qualitySize = size
    rec.quality:SetSize(size, size)
end

local function QualityAnchor(rec)
    local style, c = rec.roundLook or AB.style, M.config
    local flat = not rec.masqued and style and style.border > 0 and not style.round
        and c.borderArt ~= BORDER_ART.BLIZZARD
    return flat and rec.slotTexture or rec.button.icon
end

local function PlaceQuality(rec)
    local target = QualityAnchor(rec)
    if rec.qualityIcon == target or not target then return end
    if rec.qualityIcon then rec.quality:ClearAllPoints() end
    rec.quality:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
    rec.qualityIcon = target
end
AB.PlaceQuality = PlaceQuality

function AB.SetQuality(rec, info)
    local atlas = S.Public(info) and type(info) == "table" and info.iconInventory
    if not S.Public(atlas) or type(atlas) ~= "string" or atlas == "" then
        AB.HideQuality(rec)
        return
    end
    local texture = rec.quality
    if not texture then
        texture = S.CreateTexture(rec.button, nil, "OVERLAY", nil, 7)
        rec.quality = texture
        AB.SizeQuality(rec, rec.bar.size)
    end
    PlaceQuality(rec)
    if rec.qualityAtlas ~= atlas then
        texture:SetAtlas(atlas)
        rec.qualityAtlas = atlas
    end
    if not rec.qualityShown then
        texture:Show()
        rec.qualityShown = true
    end
end

function AB.StyleButtonFrameArt(texture, button, extent, style, aspectRatio)
    PlaceArt(texture, button, extent, style.round and style.ring, aspectRatio)
    texture:SetVertexColor(style.br, style.bg, style.bb, 1)
end

function AB.StyleDecoration(rec, size)
    local c, button, style = M.config, rec.button, rec.roundLook or AB.style
    local round = style.round
    local ringArt = style.ring or RING
    if rec.hoverRing then rec.hoverRing:SetTexture(ringArt) end
    -- A shaped button's pixel proc glow ring is made here, hidden, so a first
    -- proc (also in combat) only places and shows it (AB.GlowRing); any other
    -- button parks its ring, so its glow paths stay Suite main's.
    local pixelRing = round and c.procGlow == PROC_PIXEL
    if pixelRing and not rec.glowRing then
        rec.glowRing = rec.parkedGlowRing or S.CreateTexture(AB.DecorationHost(rec), nil, "OVERLAY", nil, 7)
        rec.parkedGlowRing = nil
        rec.glowRing:Hide()
    elseif not pixelRing and rec.glowRing then
        rec.glowRing:Hide()
        rec.parkedGlowRing, rec.glowRing = rec.glowRing, nil
    end
    if rec.glowRing then rec.glowRing:SetTexture(ringArt) end
    AB.StyleButtonShape(rec, style, true)
    -- An icon skin replaces Blizzard's frame art on square buttons and the
    -- ring of shaped ones (their state art stays: it shows pressed and checked).
    local skin, media = style.skin, AB.style.mediaBorder ~= nil
    local fancy = round or (c.borderArt == BORDER_ART.BLIZZARD and not skin and not media)
    if fancy and not rec.decorFancy and rec.native then
        -- A flat button leaves checked state to Blizzard. Read it once when
        -- a Suite overlay starts displaying it, including after Masque.
        local checked = c.castHighlight and button:GetChecked()
        rec.decorChecked = S.Public(checked) and checked == true
    end
    rec.decorFancy = fancy
    if fancy then
        local host = AB.DecorationHost(rec)
        if not rec.borderArt then
            rec.borderArt = S.CreateTexture(host, nil, "OVERLAY", nil, 5)
            rec.stateArt = S.CreateTexture(host, nil, "OVERLAY", nil, 6)
        end
        local extent = (size + c.borderExpansion * 2) * c.borderScale / 100
        -- The bar's own proportions: a button past its count has not been laid out yet.
        local aspect = (rec.bar.height or size) / size
        AB.StyleButtonFrameArt(rec.borderArt, button, extent, style, aspect)
        PlaceArt(rec.stateArt, button, extent, round and style.ring, aspect)
        rec.stateArt:SetVertexColor(AB.style.ir, AB.style.ig, AB.style.ib, 1)
        rec.stateArt:SetBlendMode("ADD")
        rec.borderArt:SetShown(c.borderSize > 0 and not skin and not media)
        AB.ShowEdges(rec.borderEdges, false)
        rec.pressBorder = false
        AB.ShowEdges(rec.pressEdges, false)
        AB.UpdateDecorState(rec)
    elseif rec.borderArt then
        rec.borderArt:Hide()
        AB.UpdateDecorState(rec)
    end
    if rec.quality then
        AB.SizeQuality(rec, size)
        PlaceQuality(rec)
    end
end

-- Current spell and override routes for procs and recommendations. Macros,
-- flyouts and slots awaiting a live repaint keep their existing checks.
local procRoutes, procPool, fallback, noButtons = {}, {}, {}, {}
AB.procFallback = fallback

local function LeaveProc(rec, spell)
    if not spell then return end
    local list = procRoutes[spell]
    list[rec] = nil
    if not next(list) then
        procRoutes[spell] = nil
        procPool[#procPool + 1] = list
    end
end

local function JoinProc(rec, spell)
    if not spell then return end
    local list = procRoutes[spell]
    if not list then
        local last = #procPool
        list = procPool[last] or {}
        procPool[last] = nil
        procRoutes[spell] = list
    end
    list[rec] = true
end

function AB.ProcButtons(spell)
    return procRoutes[spell] or noButtons
end

function AB.RouteProc(rec, spell, alias, live)
    if rec.procSpell == spell and rec.procAlias == alias and fallback[rec] == live then return end
    LeaveProc(rec, rec.procSpell)
    LeaveProc(rec, rec.procAlias)
    rec.procSpell, rec.procAlias, fallback[rec] = spell, alias, live
    JoinProc(rec, spell)
    JoinProc(rec, alias)
end

function AB.InvalidateProc(rec)
    if not rec.procSpell and not fallback[rec] then
        if not rec.filled and not rec.native then return end
    end
    rec.procPending = true
    AB.RouteProc(rec, nil, nil, true)
end

-- Assisted combat recommendation, Retail only: Forever's Camelot UI offers no
-- assisted combat setting (InterfaceOverrides.HasAssistedCombat() is false
-- there), so its options are hidden and nothing is hooked on Forever.
-- AssistedCombatManager itself does load there (forever Blizzard_ActionBar
-- .toc lists it for mainline, which Forever loads unless a file excludes
-- camelot). Blizzard computes the
-- recommendation only while its Assisted Highlight option (the
-- assistedCombatHighlight CVar) is on, and highlights its own buttons: the
-- reused buttons of bars 2-8 and the adopted stance buttons. There the Suite
-- follows Blizzard's decision; a suite button matches the spell its paint
-- cached (a macro re-reads its spell). Blizzard creates a button's highlight
-- frame on its first recommendation, which can arrive after layout.
local assistedSpell
local assistActive = false
local assistPlan
-- FrameXML fits the padded animation to 45-unit action buttons and 30-unit stance buttons.
local ACTION_ASSIST_SCALE, STANCE_ASSIST_SCALE = 66 / 45, 48 / 30
local function StyleNativeAssist(rec)
    local frame = rec.button.AssistedCombatHighlightFrame
    if not S.Public(frame) or not frame or frame == rec.sizedAssist or not CanAccessFrame(frame) then return end
    frame:SetAlpha(assistActive and 0 or 1)
    if assistActive then return end
    local bar, art = rec.bar, frame.Flipbook
    if not bar.size or not CanAccessFrame(art) then return end
    local scale = bar.index == ENUM.BAR.STANCE and STANCE_ASSIST_SCALE or ACTION_ASSIST_SCALE
    local context = M.context
    if context:UnprotectedProperty(art, "GetWidth", "SetWidth", bar.size * scale)
        and context:UnprotectedProperty(art, "GetHeight", "SetHeight", (bar.height or bar.size) * scale) then
        rec.sizedAssist = frame
    end
end
-- The ring's look: laid out again only when one of its inputs changed, so a
-- new recommendation (every few hundred milliseconds in combat) only moves
-- which rings show.
local function LayoutAssist(rec, holder)
    local bar, plan, icon = rec.bar, assistPlan, rec.button.icon
    local size = bar.size or M.config[bar.key.Size]
    local height = bar.height or size
    if holder.plan == plan and holder.roundLook == rec.roundLook and holder.layoutWidth == size
        and holder.layoutHeight == height and holder.icon == icon then return end
    local sameIcon = holder.icon == icon
    holder.plan, holder.layoutWidth, holder.layoutHeight, holder.icon = plan, size, height, icon
    holder:ClearAllPoints()
    holder:SetSize(size + plan.expansion, height + plan.expansion)
    holder:SetPoint("CENTER", rec.button, "CENTER", plan.x, plan.y)
    holder.ring:SetAllPoints(holder)
    holder.roundLook = rec.roundLook
    Art(holder.ring, rec.roundLook and rec.roundLook.ring or plan.ring)
    if not sameIcon then holder.fill:SetAllPoints(icon) end
    holder.fill:SetTexture(rec.roundLook and rec.roundLook.fill or plan.fill)
    holder.ring:SetVertexColor(plan.r, plan.g, plan.b, plan.alpha)
    holder.fill:SetVertexColor(plan.r, plan.g, plan.b, plan.fillAlpha)
    holder.ring:SetShown(plan.showRing)
    holder.fill:SetShown(plan.showFill)
end
local function ShowAssist(rec, show)
    local holder = rec.assist
    if not show then
        if holder and holder.on then
            holder.on = false
            holder:Hide()
        end
        return
    end
    if not holder then
        holder = S.CreateFrame("Frame", nil, rec.button)
        holder.ring = S.CreateTexture(holder, nil, "OVERLAY")
        holder.fill = S.CreateTexture(holder, nil, "ARTWORK")
        rec.assist = holder
    end
    LayoutAssist(rec, holder)
    if not holder.on then
        holder.on = true
        holder:Show()
    end
    AB.RaiseDecoration(rec)
end
-- Whether a button carries the current recommendation.
local function Recommended(rec)
    -- Blizzard updates its buttons before it reports the new spell.
    if rec.native or not rec.owned then
        local frame = rec.button.AssistedCombatHighlightFrame
        local shown = CanAccessFrame(frame) and frame:IsShown()
        return S.Public(shown) and shown == true
    end
    local spell = assistedSpell
    if not spell or not rec.filled then return false end
    local Pa = AB.Painter
    if not rec.procPending and rec.glowKind == Pa.GLOW_SPELL then
        return rec.glowID == spell or rec.glowOverride == spell
    end
    if rec.procPending or rec.glowKind == Pa.GLOW_DYNAMIC then
        if rec.virtual then return Pa.ButtonSpell(rec) == spell end
        return Pa.ActionSpell(rec.slot) == spell
    end
    return false
end
-- After a suite button's paint (its action or page changed).
-- Like ActionBarButtonAssistedCombatRotationFrameMixin, update the slot
-- without broadcasting events. Only the displayed recommendation can change.
local function RotationUpdate(frame, elapsed)
    local rec = frame.record
    if not M.active or rec.bar.paintDormant or not rec.filled then
        frame:Hide()
        return
    end
    frame.remaining = frame.remaining - elapsed
    if frame.remaining > 0 then return end
    frame.remaining = AssistedCombatManager:GetUpdateRate()
    C_ActionBar.ForceUpdateAction(rec.slot, true)
    local kind, id, sub = GetActionInfo(rec.slot)
    if not S.Public(kind) or not S.Public(id) or not S.Public(sub) then return end
    if sub ~= "assistedcombat" or kind ~= "spell" then
        frame:Hide()
        return
    end
    if id ~= rec.glowID then AB.Painter.Paint(rec) end
end

function AB.Rotation(rec, assisted)
    local frame = rec.rotation
    if not assisted or NS.Client.isForever then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = S.CreateFrame("Frame", nil, rec.button)
        frame.record, rec.rotation = rec, frame
        frame:SetScript("OnUpdate", RotationUpdate)
    end
    frame.remaining = AssistedCombatManager:GetUpdateRate()
    frame:Show()
end

function AB.UpdateAssist(rec)
    if assistActive then ShowAssist(rec, Recommended(rec)) end
end
local function AssistAll()
    for _, rec in pairs(AB.records) do
        if assistActive and rec.assist then LayoutAssist(rec, rec.assist) end
        ShowAssist(rec, assistActive and Recommended(rec))
    end
end

local function AssistRoute(old, current)
    for rec in pairs(AB.ProcButtons(old)) do
        if rec.owned and not rec.native then ShowAssist(rec, Recommended(rec)) end
    end
    for rec in pairs(AB.ProcButtons(current)) do
        if rec.owned and not rec.native and (not old or rec.glowID ~= old and rec.glowOverride ~= old) then
            ShowAssist(rec, Recommended(rec))
        end
    end
    for rec in pairs(fallback) do
        if rec.owned and not rec.native then ShowAssist(rec, Recommended(rec)) end
    end
end

local function RecommendationChanged(_, spellID)
    local previous = assistedSpell
    assistedSpell = S.Finite(spellID) and spellID or nil
    if previous ~= assistedSpell then
        if AB.procRoutesStale then
            AB.Painter.Walk(AB.Painter.CacheAction)
            AssistAll()
        else
            AssistRoute(previous, assistedSpell)
        end
    end
end
local function NativeHighlight(rec)
    StyleNativeAssist(rec)
    if assistActive then ShowAssist(rec, Recommended(rec)) end
end
-- Both run inside the manager's OnUpdate: isolated, so an error is reported
-- and never stops Blizzard's update.
local Dispatch = S.Dispatch
local function RecommendationHook(manager, spellID)
    if M.active and assistActive then Dispatch(RecommendationChanged, manager, spellID) end
end
local function NativeHighlightHook(_, button, shown)
    if not M.active or not S.Public(button) then return end
    local rec = AB.records[button]
    if rec and (assistActive or not S.Public(shown) or shown) then Dispatch(NativeHighlight, rec) end
end
-- Settings work for the assist keys (Controller.lua): style, look and size.
function AB.SyncAssistedDecoration()
    if NS.Client.isForever then return end
    local style = M.config.assistStyle
    if not AB.assistHooked then
        AB.assistHooked = true
        hooksecurefunc(AssistedCombatManager, "UpdateAllAssistedHighlightFramesForSpell", RecommendationHook)
        hooksecurefunc(AssistedCombatManager, "SetAssistedHighlightFrameShown", NativeHighlightHook)
    end
    assistActive = style ~= ASSIST.BLIZZARD
    local c, look = M.config, AB.style
    local r, g, b = S.RGB(c.assistColor)
    local alpha = c.assistAlpha / 100
    assistPlan = { x = c.assistX, y = c.assistY, expansion = c.assistExpansion * 2, r = r, g = g, b = b,
        alpha = alpha, fillAlpha = alpha * .35, ring = look.round and look.ring, fill = look.round and look.fill or WHITE,
        showRing = style == ASSIST.RING or style == ASSIST.RING_AND_FILL,
        showFill = style == ASSIST.FILL or style == ASSIST.RING_AND_FILL }
    local spell = AssistedCombatManager.lastNextCastSpellID
    assistedSpell = S.Finite(spell) and spell or nil
    for _, rec in pairs(AB.records) do
        rec.sizedAssist = nil
        StyleNativeAssist(rec)
    end
    AssistAll()
end
function AB.StopAssist()
    assistActive, assistedSpell = false, nil
    for _, rec in pairs(AB.records) do
        ShowAssist(rec, false)
        local frame = rec.button.AssistedCombatHighlightFrame
        if CanAccessFrame(frame) then frame:SetAlpha(1) end
    end
end
