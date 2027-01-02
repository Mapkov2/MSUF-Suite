local _, private = ...
local suite = assert(_G.MSUFSuite, 'MSUF_Suite is required')
private.NS, private.Suite = suite, suite.Suite
local S = private.Suite

-- The QoL card palette (MSUF_Suite/Core/QoLCardPalette.lua): the module's look
-- (S.QoLStyle), a look by its index (S.QoLPalette), one colour on a texture
-- (S.QoLColor) and a module card's fill and frame lines (S.PaintQoLCard).
local Palette = suite.QoLCardPalette
S.QoLStyle, S.QoLPalette, S.QoLColor, S.PaintQoLCard = Palette.Style, Palette.ByIndex, Palette.Color, Palette.Paint

-- The warning sound of the alerts that offer one ("Play a warning sound",
-- config.sound). choice: a pick from the Cooldown Manager's sound list
-- (config.soundChoice, Options CooldownManagerSounds.lua): "kit:<id>",
-- "file:<id>" or "lsm:<name>"; "" or a missing shared sound plays the raid warning.
-- A Cooldown Viewer kit plays its file (suite.CDM.SoundKitFiles), as the CDM
-- does: Forever has every file but lacks 26 of those kits.
function S.QoLWarningSound(choice)
    local kind, arg
    if type(choice) == "string" then kind, arg = choice:match("^(%l+):(.+)$") end
    local id = tonumber(arg)
    if kind == "kit" and id then
        local file = suite.CDM.SoundKitFiles[id]
        if file then return PlaySoundFile(file, "Master") end
        return PlaySound(id, "Master")
    end
    if kind == "file" and id then return PlaySoundFile(id, "Master") end
    if kind == "lsm" then
        local media = suite.SharedMedia()
        local path = media and media:Fetch("sound", arg, true)
        if path then return PlaySoundFile(path, "Master") end
    end
    PlaySound(SOUNDKIT.RAID_WARNING, "Master")
end

-- "Pulse while shown" on a card `host`: a slow alpha beat while it shows. The
-- animation is built on the first refresh that turns it on and runs only while
-- the card is visible; modules call this from their refresh, never per value.
local pulses = setmetatable({}, { __mode = "k" })
function S.QoLPulse(host, on)
    local group = pulses[host]
    if on and not group then
        group = host:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(.45)
        fade:SetDuration(.6)
        fade:SetSmoothing("IN_OUT")
        host:HookScript("OnShow", function() if group.on then group:Play() end end)
        host:HookScript("OnHide", function() group:Stop() end)
        pulses[host] = group
    end
    if not group then return end
    group.on = on == true
    if group.on and host:IsVisible() then
        if not group:IsPlaying() then group:Play() end
    else
        group:Stop()
    end
end

-- The text style choices of a surface (NS.AddQoLTextStyle: outline, rendering
-- and shadow) on one font string. An unknown outline keeps the plain outline.
local OUTLINES = { "", "OUTLINE", "THICKOUTLINE" }
function S.QoLStyleText(fontString, config, font, size)
    S.SetStyledFont(fontString, font, size, OUTLINES[config.fontOutline] or "OUTLINE", config.fontRendering,
        config.fontShadow, config.fontShadowOpacity, config.fontShadowDistance)
end

-- A settings table is edited in place. Compare once per display before walking
-- a pool of labels. A font that becomes readable later advances FontRevision.
function S.QoLTextChanged(owner, c, tint)
    local rev = S.FontRevision or 0
    if owner.textRevision == rev and owner.textFont == c.font and owner.textSize == c.fontSize
        and owner.textOutline == c.fontOutline and owner.textRendering == c.fontRendering
        and owner.textShadow == c.fontShadow and owner.textOpacity == c.fontShadowOpacity
        and owner.textDistance == c.fontShadowDistance and owner.textTint == tint then return false end
    owner.textRevision, owner.textFont, owner.textSize = rev, c.font, c.fontSize
    owner.textOutline, owner.textRendering, owner.textShadow = c.fontOutline, c.fontRendering, c.fontShadow
    owner.textOpacity, owner.textDistance, owner.textTint = c.fontShadowOpacity, c.fontShadowDistance, tint
    return true
end

------------------------------------------------------------------ cards
-- A card of a QoL module: a frame on UIParent (spec.kind, else a Frame)
-- above the game world, without the mouse unless spec.mouse, of spec.width
-- by spec.height when given. Its BACKGROUND fill covers it; its BORDER lines
-- are four, a frame spec.edge pixels wide, or one down its left side,
-- spec.stripe pixels wide. spec.fill and spec.line ({ r, g, b, a }) color
-- them until the module paints its palette (S.PaintQoLCard). parent: a menu
-- sample's stage (S.QoLCardSample) in place of UIParent. Returns the host,
-- the fill and the lines (the four, or the stripe).
local function FrameLines(host, spec)
    local lines = {}
    for i = 1, 4 do lines[i] = S.CreateTexture(host, nil, "BORDER") end
    local line = spec.line
    S.PlaceEdges(lines, host, spec.edge, line[1], line[2], line[3], line[4])
    return lines
end

local function Stripe(host, spec)
    local stripe = S.CreateTexture(host, nil, "BORDER")
    stripe:SetPoint("TOPLEFT")
    stripe:SetPoint("BOTTOMLEFT")
    stripe:SetWidth(spec.stripe)
    if spec.line then stripe:SetColorTexture(unpack(spec.line)) end
    return stripe
end

function S.QoLCard(spec, parent)
    local host = S.CreateFrame(spec.kind or "Frame", nil, parent or UIParent)
    if spec.width then host:SetSize(spec.width, spec.height) end
    host:SetFrameStrata(parent and parent:GetFrameStrata() or "HIGH")
    if parent then host:SetFrameLevel(parent:GetFrameLevel() + 2) end
    host:EnableMouse(spec.mouse == true)
    local fill = S.CreateTexture(host, nil, "BACKGROUND")
    fill:SetAllPoints(host)
    fill:SetColorTexture(unpack(spec.fill))
    local lines = spec.edge and FrameLines(host, spec) or Stripe(host, spec)
    return host, fill, lines
end

-- A module card's menu sample (Pages/QualityOfLife/QualityOfLifePreview.lua):
-- build(view, parent) makes it once under parent[field], paint(view, config)
-- repaints it, and it fits the viewport. Returns its host.
function S.QoLCardSample(parent, field, spec, build, paint, config, viewport)
    local view = parent[field]
    if not view then
        view = {}
        build(view, parent)
        parent[field] = view
    end
    paint(view, config)
    if viewport then
        view.host:SetScale(math.min(viewport.scale, viewport.width / spec.width, viewport.height / spec.height))
    end
    view.host:Show()
    return view.host
end

-- Places a Suite-owned surface on UIParent from its settings: the same
-- anchor point of both (config.point, an index into the Suite's anchor
-- points, else fallback or CENTER) at config.x and config.y, at
-- config.scale percent. Returns that point.
function S.PlaceHost(host, config, fallback)
    local point = suite.AnchorPoints[config.point] or fallback or "CENTER"
    host:ClearAllPoints()
    local target = config.frameAnchor
    local parent = (target or "") ~= "" and S.MoverParent(host, target, point) or UIParent
    host:SetPoint(point, parent, point, config.x, config.y)
    host:SetScale(config.scale / 100)
    return point
end

-- S.QoLLabel, S.QoLWindow and the copy dialog live in the shared runtime
-- (MSUF_Suite_Modules/Dialogs.lua): the Chat addon uses them too.

------------------------------------------------------------------ shapes
-- STYLE > Shapes on QoL surfaces (MSUF_Suite/Core/Shape.lua; targets in
-- Core/Catalog/Shapes.lua). Modules call these from their refresh or layout,
-- never per value. Square is today's art: a surface that never left it never
-- reaches a painter, and the painters keep what they applied, so a repeat
-- makes no client call.
local WEAK = { __mode = "k" }
local shapedBars, panelMasks = setmetatable({}, WEAK), setmetatable({}, WEAK)
local rings, swapped = setmetatable({}, WEAK), setmetatable({}, WEAK)

-- The bar `bar` of the target `id` (ShapeArt.ShapeBar): `fill` is its moving
-- texture, `...` span the whole bar. Returns the material, nil for square.
-- SetStatusBarTexture with a file keeps the bar's fill texture and its masks;
-- a fill the client replaced (a texture object set instead) is masked again.
function S.QoLShapeBar(id, bar, fill, ...)
    local art, shaped = suite.ShapeArt, shapedBars[bar]
    local _, material = art.Follow(id)
    if material == nil and not shaped then return end
    if shaped and shaped ~= fill then art.ShapeBar(bar, nil, shaped, ...) end
    shapedBars[bar] = fill
    art.ShapeBar(bar, material, fill, ...)
    return material
end

-- Clips the fill and art `...` of a panel on `host` to the window shape of
-- the target `id` (Skin.MaskOwnedWindow), false: square. Returns that
-- geometry; nil for square, without the Skin addon, or while combat refuses
-- the mask (the next refresh tries again).
function S.QoLShapePanel(id, host, ...)
    return S.QoLShapePanelTrial(id, nil, host, ...)
end

function S.QoLShapePanelTrial(id, trial, host, ...)
    local Shape, state = suite.Shape, panelMasks[host]
    local family = id and Shape.Family(id, trial) or "square"
    local geometry = family ~= "square" and suite.Skin.GetWindowShape(family, trial and Shape.Strength(family) or Shape.Size(id), Shape.Lean(id)) or nil
    if not (geometry or state) then return end
    state = suite.Skin.MaskOwnedWindow(host, state, geometry, ...)
    panelMasks[host] = state
    return state and state.active and geometry or nil, state
end

-- A ring over `host` in the shape of `geometry` (S.QoLShapePanel), on the
-- draw layer of the square `lines` it stands in for, `width` px wide (the
-- module's border size; the Skin draws 1 and 2 px edges); nil for square.
function S.QoLRing(host, geometry, lines, width)
    if not geometry then return nil end
    local edge = (width or 1) >= 2 and 2 or true
    local ring = rings[host]
    if not ring then
        local layer, sublevel = lines[1]:GetDrawLayer()
        ring = { texture = S.CreateTexture(host, nil, layer, nil, sublevel) }
        ring.texture:SetAllPoints(host)
        rings[host] = ring
    end
    if ring.geometry ~= geometry or ring.edge ~= edge then
        ring.geometry, ring.edge = geometry, edge
        suite.Skin.ShapeOwnedTexture(ring.texture, geometry, edge)
    end
    return ring.texture
end

-- A shaped outline (a ring or a bar's rim) in place of the square `lines`:
-- they turn clear on every call that gives one (their alpha is this helper's,
-- so a module's repaint of their colour and visibility stays), and the
-- outline takes r, g, b, a and shows while lines[1] shows. nil brings the
-- lines back. Returns the outline.
function S.QoLSwapLines(lines, outline, r, g, b, a)
    local previous = swapped[lines]
    if previous and previous ~= outline then previous:Hide() end
    if outline or previous then
        for i = 1, #lines do lines[i]:SetAlpha(outline and 0 or 1) end
    end
    swapped[lines] = outline
    if not outline then return nil end
    outline:SetVertexColor(r, g, b, a or 1)
    outline:SetShown(lines[1]:IsShown())
    return outline
end

-- A card drawn like S.QoLCard on the target `id` (false: square): its fill
-- and `stripe` clipped to the shape, its four frame `lines`, when given,
-- swapped for a ring in the colour `hex` at `alpha`.
function S.QoLShapeCard(id, host, fill, stripe, lines, hex, alpha)
    local geometry = S.QoLShapePanel(id, host, fill, stripe)
    if not (lines and (geometry or swapped[lines])) then return end
    local r, g, b = suite.RGB(hex)
    S.QoLSwapLines(lines, S.QoLRing(host, geometry, lines), r, g, b, alpha)
end

-- MSUF's icon shape for the target `id` (ShapeArt.IconShape: nil while
-- square or on a host without it) on the texture `icon`, masked by `owner`
-- (one icon per owner, HostBridge.ApplyIconShape), and on the swipe of
-- `cooldowns`. The icon's square frame `lines`, when given, give way to the
-- shape's ring in r, g, b. Returns that ring for the module's own recolours.
local iconShapes, iconRings = setmetatable({}, WEAK), setmetatable({}, WEAK)
function S.QoLShapeIcon(id, owner, icon, cooldowns, lines, r, g, b, trial)
    local bridge, shape = suite.HostBridge, suite.ShapeArt.Follow(id, trial)
    if shape ~= iconShapes[owner] then
        iconShapes[owner] = shape
        bridge.ApplyIconShape(owner, shape or "RECTANGLE", icon, cooldowns, icon)
    end
    if not lines then return nil end
    local art, ring = shape and bridge.IconShapeArt(shape), iconRings[owner]
    if art and not ring then
        local layer, sublevel = lines[1]:GetDrawLayer()
        ring = S.CreateTexture(owner, nil, layer, nil, sublevel)
        ring:SetAllPoints(icon)
        iconRings[owner] = ring
    end
    if art and ring.art ~= art then
        ring.art = art
        ring:SetTexture(art)
    end
    return S.QoLSwapLines(lines, art and ring or nil, r, g, b, 1)
end

-- A restricted client action (using a bag item, cancelling an aura). The
-- client refuses one with ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN
-- instead of a Lua error; both events fire while the call runs. True when the
-- call returned without a refusal; a call that raises is reported.
-- Blizzard answers a refusal with its own notice (the interface-action
-- message or the ADDON_ACTION_FORBIDDEN popup), so callers check the known
-- restriction states first and stop after one refusal.
-- Calls nest (an action may run another restricted call): every level sees
-- the refusals made while it ran, inner ones included, and the watch stays
-- registered until the outermost call returns.
local refusalWatch, depth, refused = nil, 0, false
local function Refused()
    if depth > 0 then refused = true end
end

function S.QoLRestrictedCall(action, ...)
    if not refusalWatch then
        refusalWatch = S.CreateFrame("Frame")
        refusalWatch:SetScript("OnEvent", Refused)
    end
    if depth == 0 then
        refusalWatch:RegisterEvent("ADDON_ACTION_BLOCKED")
        refusalWatch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
    end
    local outer = refused
    depth, refused = depth + 1, false
    local ok = S.Dispatch(suite.Finish, action, ...)
    local mine = refused
    depth, refused = depth - 1, outer or mine
    if depth == 0 then
        refused = false
        refusalWatch:UnregisterEvent("ADDON_ACTION_BLOCKED")
        refusalWatch:UnregisterEvent("ADDON_ACTION_FORBIDDEN")
    end
    return ok == true and not mine
end

-- Windows that give C_Container.UseContainerItem another meaning (sell,
-- deposit, attach, trade, post, socket, upgrade, scrap, insert): Blizzard's
-- own list in ContainerFrameItemButton_OnClick (ContainerFrame.lua) plus the
-- scrapper, item interaction and socket windows. Load-on-demand windows exist
-- only once Blizzard loaded them.
local ITEM_USE_WINDOWS = {
    "MerchantFrame", "BankFrame", "GuildBankFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame",
    "ItemUpgradeFrame", "ObliterumForgeFrame", "ChallengesKeystoneFrame", "AzeriteRespecFrame",
    "RuneforgeFrame", "ScrappingMachineFrame", "ItemInteractionFrame", "ItemSocketingFrame",
}

-- The name of the first such window that is open, leaving out except.
function S.QoLItemUseWindow(except)
    for i = 1, #ITEM_USE_WINDOWS do
        local name = ITEM_USE_WINDOWS[i]
        local frame = name ~= except and _G[name]
        if frame and frame:IsShown() then return name end
    end
end

-- The content a per-zone switch refers to: "world", "party" (dungeons,
-- scenarios and delves), "raid" or "pvp" (battlegrounds and arenas); nil
-- while the instance state is unreadable or of another kind.
local INSTANCE_KINDS = { party = "party", scenario = "party", raid = "raid", pvp = "pvp", arena = "pvp" }
function S.InstanceKind()
    local inside, kind = IsInInstance()
    if not S.Public(inside) or not S.Public(kind) then return nil end
    if inside ~= true then return "world" end
    return INSTANCE_KINDS[kind]
end
