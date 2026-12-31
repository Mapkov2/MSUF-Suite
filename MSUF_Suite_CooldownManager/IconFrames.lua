local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Create the pooled icon frames and bind their cooldown, tooltip and ping scripts.
local K, owner = C.Const, {}
local TotemCoverage, issecret = C.TotemCoverage or C.EMPTY, NS.IsSecret

------------------------------------------------------------------ scripts
local function CooldownDone(cooldown)
    local icon = owner[cooldown]
    if icon then C.Time.Done(icon, cooldown) end
end

local hovered
local function OnEnter(icon)
    local entry = icon.entry
    if not entry then return end
    local view, bar = C.views[entry.slot], C.bars[entry.slot]
    if not view or (bar and bar.hidden) then return end
    hovered = icon
    if entry.src == "t" and TotemCoverage.Hover and TotemCoverage.Hover(icon) then return end
    if not view.tooltips or NS.Safety.IsForbidden(GameTooltip) then return end
    local tip = GameTooltip
    GameTooltip_SetDefaultAnchor(tip, icon)
    local slot = entry.equipSlot or (entry.src == "e" and entry.id)
    if entry.blank then
        tip:SetText(entry.name)
    elseif entry.src == "p" then
        tip:SetText(S.Text("Empty bar - preview"))
        tip:AddLine(S.Text("Add spells to this bar in the Cooldown Manager. Preview slots disappear when you close the editor."), .8, .8, .8, true)
    elseif slot then
        tip:SetInventoryItem("player", slot)
    elseif entry.src == "t" then
        if entry.cooling then tip:SetTotem(entry.id) else tip:SetText(entry.name) end
    elseif entry.src == "i" or entry.categoryItem then
        tip:SetItemByID(entry.categoryItem or entry.itemID or entry.id)
    else
        local spell = entry.tooltip or entry.spell or entry.base
        if not spell then
            tip:Hide()
            return
        end
        tip:SetSpellByID(spell)
    end
    tip:Show()
end

local function OnLeave(icon)
    if hovered ~= icon then return end
    hovered = nil
    if TotemCoverage.Leave then TotemCoverage.Leave(icon) end
    NS.Safety.HideOwnedTooltip(icon)
end

-- Match Blizzard's CooldownViewer ping target order: equipped/bag items,
-- consumable categories, then spells. IDs in the plan are plain values from
-- Catalog/Resolve; an empty equipment slot has no item to ping.
local function PingTarget(entry)
    if not entry then return end
    local item = entry.src == "i" and entry.categoryItem or entry.itemID
    if item then return "itemID", item end
    local category = entry.spellCategory
    if category then return "spellCategoryID", category end
    local spell = entry.spell or entry.base
    if spell then return "spellID", spell end
end

local function IsPingable(icon)
    return icon.entry ~= nil and icon.ping == true and PingTarget(icon.entry) ~= nil
end

local function NoRadialWheel() return false end

local function PingInfo(icon)
    local key, id = PingTarget(icon.entry)
    if key then return { [key] = id } end
    return {}
end

-- An opaque square edge overlays the artwork. Keep swipes inside it, and
-- follow the texture directly when it is a masked icon or part of a timer row.
local function PlaceSwipe(cooldown, owner, texture, inset)
    if cooldown.cdInset == inset then return end
    cooldown.cdInset = inset
    cooldown:ClearAllPoints()
    if inset > 0 then
        cooldown:SetPoint("TOPLEFT", owner, "TOPLEFT", inset, -inset)
        cooldown:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", -inset, inset)
    else
        cooldown:SetAllPoints(texture)
    end
end

local function NewCooldown(icon, inset)
    local cooldown = S.CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    PlaceSwipe(cooldown, icon, icon.tex, inset or 0)
    cooldown:SetScript("OnCooldownDone", CooldownDone)
    owner[cooldown] = icon
    return cooldown
end

local function CreateIcon(parent, pingable)
    local icon = S.CreateFrame("Frame", nil, parent, pingable and "PingReceiverAttributeTemplate" or nil)
    if pingable then
        icon.GetIsPingable = IsPingable
        icon.GetAllowRadialWheel = NoRadialWheel
        icon.GetTargetInfo = PingInfo
    end
    icon.Icon = S.CreateTexture(icon, nil, "ARTWORK")
    icon.tex = icon.Icon
    icon.cd = NewCooldown(icon)
    icon.edges = K.NewEdges(icon, 7)
    -- Stacks and the keybind sit on their own frame above the swipe and the
    -- glows; the countdown is the swipe's own text (see Texts).
    local over = S.CreateFrame("Frame", nil, icon)
    over:SetAllPoints(icon)
    icon.over = over
    icon.count = S.CreateFontString(over, nil, "OVERLAY")
    icon:SetScript("OnEnter", OnEnter)
    icon:SetScript("OnLeave", OnLeave)
    icon:SetScript("OnHide", OnLeave)
    icon:EnableMouse(false)
    icon.mouse = false
    return icon
end

-- A text on its own MSUF layer (1-30) as a frame level on the shared scale, nil on Auto (the icon's order).
-- Ties in a layer: charge timer, then countdown and stacks by Text on top. Menu samples keep that order from
-- the sample (behind it while the bar's layer is higher). Style passes only, never a hot path.
local DETAIL = { charge = 19, under = 20, stacks = 21, over = 22 }
local function TextLevel(frame, sample, view, layer, detail)
    if type(layer) ~= "number" or layer <= 0 then return nil end
    if not sample then return S.OwnedElementLevel(layer, detail) end
    local bar = type(view.layer) == "number" and view.layer > 0 and view.layer or 0
    return math.max(0, frame:GetFrameLevel() + (layer - bar) * 32 + detail)
end

-- The native aura button covers the icon only while its aura is present.
-- Leave both clocks running underneath it for an immediate return on expiry,
-- dispel or target change. No visibility reads from sealed aura buttons.
local SOURCE = NS.CDM.AURA_COUNTDOWN
local function TimerSource(icon, view, ov)
    local entry = icon.entry
    if icon.sample or not entry or not entry.hasAura or not entry.auraIDs or view.numbers or view.cooldownDuration then return end
    local show = ov.showAura
    if show == nil then show = view.showAura or ov.itemAura end
    if show then return ov.auraCountdown or SOURCE.AURA end
end

local function ChargeLevel(icon, view, base)
    if icon.timerSource == SOURCE.AURA then return base + K.LEVEL.fill end
    return TextLevel(icon, icon.sample, view, view.cdLayer, DETAIL.charge)
        or base + (icon.timerSource == SOURCE.COOLDOWN and K.LEVEL.countdown or K.LEVEL.charge)
end

local function PlaceTimers(icon, view, ov, sampleSource)
    local top, base = K.Choice(ov.textTop, K.BarStacksTop(view)), icon:GetFrameLevel()
    local source = sampleSource or TimerSource(icon, view, ov)
    if icon.lastTop == top and icon.textBaseLevel == base and icon.timerSource == source then return end
    icon.lastTop, icon.textBaseLevel, icon.timerSource = top, base, source
    icon.cd:SetFrameLevel(source == SOURCE.AURA and base + K.LEVEL.fill
        or TextLevel(icon, icon.sample, view, view.cdLayer, top and DETAIL.under or DETAIL.over)
        or base + (top and K.LEVEL.countdown or K.LEVEL.top))
    if icon.chargeCd then icon.chargeCd:SetFrameLevel(ChargeLevel(icon, view, base)) end
end

-- Stacks on their own layer get a frame of their own (made on the first such style pass, kept); Auto puts it
-- back at the text frame's level.
local function PlaceCountLevel(icon, view)
    local level, host = TextLevel(icon, icon.sample, view, view.stackLayer, DETAIL.stacks), icon.countHost
    if not (level or host) then return end
    if not host then
        host = S.CreateFrame("Frame", nil, icon)
        host:SetAllPoints(icon)
        icon.countHost = host
        icon.count:SetParent(host)
    end
    host:SetFrameLevel(level or icon.over:GetFrameLevel())
end

C.IconFrames = { Leave = OnLeave, Create = CreateIcon, Cooldown = NewCooldown, PlaceSwipe = PlaceSwipe, PingTarget = PingTarget,
    TextLevel = TextLevel, PlaceCountLevel = PlaceCountLevel, TEXT_DETAIL = DETAIL, PlaceTimers = PlaceTimers, ChargeLevel = ChargeLevel }
