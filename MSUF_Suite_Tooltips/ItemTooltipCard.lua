local _, NS = ...

-- Keep the native detail lines, widgets, comparison data and fade.
local Card, Vitals = NS.ItemTooltipCard, NS.TooltipVitals
local Safety, ComparisonLayout, Palette = NS.Safety, NS.TooltipComparisonLayout, NS.TooltipPalette
local HEIGHT, MIN_CARD_WIDTH = 48, 160
Card.HeaderBaseHeight = HEIGHT
local Caption = NS.TooltipComparisonCaption
local dataTypes = Enum.TooltipDataType
local ITEM, SPELL, UNIT, AURA = dataTypes.Item, dataTypes.Spell, dataTypes.Unit, dataTypes.UnitAura
local OBJECT, QUEST = dataTypes.Object, dataTypes.Quest
local nativeNames = { [UNIT] = true }
if OBJECT then nativeNames[OBJECT] = true end
if QUEST then nativeNames[QUEST] = true end
local spellLabels = {
    [SPELL] = "Spell", [AURA] = "Buffs and debuffs", [dataTypes.PetAction] = "Pet",
    [dataTypes.Totem] = "Totems", [dataTypes.Flyout] = "Spell", [dataTypes.Macro] = "Macros",
}
local events, installed, active, comparisonHooked
local views, appliedStyle = {}, {}
local corePanel, panelStyle, unifiedCard, borderMode, cardBackingMode, cardShape
local panelLinked, Setting = false, Card.Setting

local function ReleaseBacking(view)
    if not view.nativeTitle then return end
    view.backing:Hide()
    NS.Cosmetics.Restore(view.nativeTitle, view)
    NS.TooltipChrome.SetCardBacking(view.tip, nil)
    view.nativeTitle = nil
end

-- The backing can extend past either native edge while sharing its baseline.
local function SetVitalsBounds(view, width, left, right, fitAnchor)
    if view.vitals and view.vitals.Enabled then
        view.vitalsBounds = fitAnchor ~= nil or left ~= 0 or right ~= 0 or nil
        view.vitals.NativeResized(view.tip, width, left, right, fitAnchor)
    else
        view.vitalsBounds = nil
    end
end

local function Hide(view)
    if view.vitalsBounds then SetVitalsBounds(view, nil, 0, 0) end
    Caption.Release(view)
    if view.header.frame:IsShown() then view.header.frame:Hide() end
    if view.outline.frame:IsShown() then view.outline.frame:Hide() end
    ReleaseBacking(view)
    if view.secretTitle then
        view.header.title:SetText("")
        view.secretTitle = nil
    end
    if view.header.secretIcon then
        view.header.icon:SetTexture(nil)
        view.header.secretIcon, view.kind = false, nil
    end
    Card.ReachChanged(view.tip)
end

local EMPTY = {}
local function OwnerItemLink(tip)
    local _, link = Safety.Call(tip, "GetItem")
    if Safety.Public(link) and type(link) == "string" and link ~= "" then return link end
end

local function PrimaryData(view, allowHidden, info)
    local tip = view.tip
    if not tip or Safety.IsForbidden(tip) or (not allowHidden and Safety.Read(tip, "IsShown") ~= true) then return end
    if not allowHidden then info = Safety.Call(tip, "GetPrimaryTooltipData") end
    if not Safety.Public(info) then return EMPTY, view.nativeKind end
    if info == nil then
        local link = OwnerItemLink(tip)
        if link then return EMPTY, ITEM, link end
        return
    end
    if type(info) ~= "table" or not canaccesstable(info) then return EMPTY, view.nativeKind end
    local kind = info.type
    if Safety.Public(kind) and kind ~= nil then return info, kind end
    return EMPTY, view.nativeKind
end

local function PositiveNumber(value)
    return Safety.Public(value) and type(value) == "number" and value > 0 and value < math.huge and value or nil
end

local function ItemKey(info)
    local link = info.hyperlink
    if Safety.Public(link) and type(link) == "string" and link ~= "" then return link end
    local guid = info.guid
    if Safety.Public(guid) and type(guid) == "string" and guid ~= "" then
        link = C_Item.GetItemLinkByGUID(guid)
        if Safety.Public(link) and type(link) == "string" and link ~= "" then return link end
    end
    return PositiveNumber(info.id)
end

function Card.ReadItem(key)
    local link = type(key) == "string" and key
    local _, _, quality, base, _, kind, subclass, _, _, icon = C_Item.GetItemInfo(key)
    if not PositiveNumber(icon) then
        local _, itemType, itemSubclass, _, file = C_Item.GetItemInfoInstant(key)
        kind, subclass, icon = itemType, itemSubclass, file
    end
    local level = link and (PositiveNumber(C_Item.GetDetailedItemLevelInfo(link)) or PositiveNumber(base))
    if not Safety.Public(quality) or type(quality) ~= "number" then quality = nil end
    if not Safety.Public(subclass) or type(subclass) ~= "string" or subclass == "" then subclass = kind end
    if not Safety.Public(subclass) or type(subclass) ~= "string" then subclass = nil end
    return PositiveNumber(icon), subclass, level and NS.SuiteCore().Text("Item level %d"):format(level), quality
end

local function DisplayTexture(texture)
    if not Safety.Public(texture) then
        local client = NS.SuiteCore().Client
        if not client or not client.SecretCaps or client.HasSecretCaps(texture, client.SecretCaps.Asset) then return texture end
        return nil
    end
    if type(texture) == "string" and texture ~= "" then return texture end
    return PositiveNumber(texture)
end

local function ReadIcon(region)
    if not Safety.Public(region) or region == nil or Safety.Read(region, "IsShown") == false then return end
    local texture = Safety.Call(region, "GetTexture")
    local icon = DisplayTexture(texture)
    if Safety.Public(texture) or not Safety.Public(icon) or icon ~= nil then return icon end
    return DisplayTexture(Safety.Call(region, "GetTextureFileID"))
end

local function OwnerIcon(tip)
    local owner = Safety.Read(tip, "GetOwner")
    if not owner or Safety.IsForbidden(owner) then return end
    local icon = ReadIcon(Safety.Field(owner, "Icon"))
    if not Safety.Public(icon) or icon ~= nil then return icon end
    return ReadIcon(Safety.Field(owner, "icon"))
end

local function NativeIconSource(tip)
    local source = Safety.Read(tip, "GetPrimaryTooltipInfo")
    if type(source) ~= "table" or not canaccesstable(source) then return end
    local getter = source.getterName
    if not Safety.Public(getter) or getter ~= "GetAction" and getter ~= "GetSpellByID" then return end
    local args = source.getterArgs
    if not Safety.Public(args) or type(args) ~= "table" or not canaccesstable(args) then return end
    local id = PositiveNumber(args[1])
    if not id then return end
    if getter == "GetSpellByID" then return id end
    -- GetAction supplies the slot even when an anchor owns the tooltip and no spell ID is public.
    if id % 1 == 0 then return nil, DisplayTexture(C_ActionBar.GetActionTexture(id)) end
end

local function DataKey(tip, info, kind, link)
    if kind == ITEM then return link or ItemKey(info) end
    if nativeNames[kind] then return kind end
    if not spellLabels[kind] or not Setting("icon") then return end
    -- Use the rendered icon because spell lookups can miss overrides or fail during cooldowns.
    local icon = OwnerIcon(tip)
    local publicIcon = Safety.Public(icon)
    if publicIcon and icon ~= nil then return nil, icon end
    local sourceID, sourceIcon = NativeIconSource(tip)
    local publicSource = Safety.Public(sourceIcon)
    if publicSource and sourceIcon ~= nil then return nil, sourceIcon end
    if not publicIcon then return nil, icon end
    if not publicSource then return nil, sourceIcon end
    if kind == SPELL then return PositiveNumber(info.id) or sourceID end
end

local sourceColor = {}
local function ReadData(kind, key, text, ownerIcon)
    if kind == ITEM then
        if not key then return text end
        local icon, itemType, level, quality = Card.ReadItem(key)
        return text, icon, itemType, level, quality
    elseif spellLabels[kind] then
        local icon = ownerIcon
        if key then icon = DisplayTexture(C_Spell.GetSpellTexture(key)) end
        return text, icon, NS.SuiteCore().Text(spellLabels[kind])
    elseif nativeNames[kind] then
        return text, nil, nil, nil, sourceColor.r and sourceColor or nil
    end
end

local function HeaderRoom(tip, title, reserve)
    local width, tipScale = Safety.ReadPair(tip, "GetWidth", "GetEffectiveScale")
    local screen, screenScale = Safety.ReadPair(UIParent, "GetTop", "GetEffectiveScale")
    if not (width and width > 0 and screen and tipScale and tipScale > 0 and screenScale and screenScale > 0) then return end
    local ratio = tipScale / screenScale
    local height = Card.HeaderHeight()
    local top, bottom = Safety.ReadPair(title, "GetTop", "GetBottom")
    local tipTop = Safety.Read(tip, "GetTop")
    if not (top and bottom and tipTop) then return end
    if top - bottom < height - 4 and (bottom + height + reserve) * ratio <= screen then
        return width, bottom - tipTop - 1, ratio
    end
    return width
end

local function PaintBacking(view, title, level)
    local chrome, tip = NS.TooltipChrome, view.tip
    if not unifiedCard or not chrome or level < 1 or not chrome.IsActive(tip)
        or not Safety.CanDecorate(title) then
        ReleaseBacking(view)
        return false
    end
    if not view.backing then
        if not Safety.CanCreateRegions(tip) then return false end
        local backing = Card.CreateBacking(tip, level - 1)
        if not backing then return false end
        backing:SetPoint("TOPLEFT", view.header.frame, "TOPLEFT")
        backing:SetPoint("TOPRIGHT", view.header.frame, "TOPRIGHT")
        backing:SetPoint("BOTTOM", tip, "BOTTOM")
        view.backing = backing
    elseif view.backing:GetFrameLevel() ~= level - 1 then
        view.backing:SetFrameLevel(level - 1)
    end
    if view.nativeTitle and view.nativeTitle ~= title then ReleaseBacking(view) end
    if not chrome.SetCardBacking(tip, cardBackingMode) then
        ReleaseBacking(view)
        return false
    end
    if not view.nativeTitle or Safety.Read(title, "GetAlpha") ~= 0 then
        if not NS.Cosmetics.Fade(title, view) then
            ReleaseBacking(view)
            chrome.SetCardBacking(tip, nil)
            return false
        end
    end
    view.nativeTitle = title
    NS.Surface.Shape(view.backing, cardShape)
    if not view.backing:IsShown() then view.backing:Show() end
    return true
end

local function ComparisonFrames(tip)
    local tips = Safety.Field(tip, "shoppingTooltips")
    if Safety.Public(tips) and type(tips) == "table" and canaccesstable(tips) then return tips[1], tips[2] end
end

local function HasComparison(tip)
    local primary, secondary = ComparisonFrames(tip)
    return Safety.Public(primary) and Safety.Read(primary, "IsShown") == true
        or Safety.Public(secondary) and Safety.Read(secondary, "IsShown") == true
end

-- A narrow card widens away from the tooltip's anchored edge, so a right
-- corner keeps its corner. The screen edges still clamp it.
local function HeaderInsets(tip, width, ratio)
    local extra = MIN_CARD_WIDTH - width
    local right, screenRight = Safety.Read(tip, "GetRight"), Safety.Read(UIParent, "GetRight")
    local left, screenLeft = Safety.Read(tip, "GetLeft"), Safety.Read(UIParent, "GetLeft")
    if not (right and screenRight and left and screenLeft) then return 0, 0 end
    local roomRight, roomLeft = math.max(0, screenRight / ratio - right), math.max(0, left - screenLeft / ratio)
    local point = Safety.Read(tip, "GetPoint", 1)
    if type(point) == "string" and point:find("RIGHT", 1, true) then
        local grow = math.min(extra, roomLeft)
        return -grow, math.min(extra - grow, roomRight)
    end
    local grow = math.min(extra, roomRight)
    return -math.min(extra - grow, roomLeft), grow
end

-- A held tooltip keeps the whole card in its corner, or clear of the element it stands
-- above or below: the header can reach above the native tooltip and the unit bars below it.
local corners = {}

local function Reach(tip)
    local view, top = views[tip], 0
    local header = view and view.header
    if header and header.offset and header.frame:IsShown() then top = math.max(0, header.offset + (header.height or 0)) end
    return top, Vitals.Depth(tip)
end

local function PlaceCorner(tip, corner, nativeAnchor, aligned)
    local top, bottom = Reach(tip)
    local y = corner.y + (corner.top and -top or bottom)
    if aligned and y == corner.placedY and Safety.Read(tip, "GetNumPoints") == 1 then return true end
    corner.placedY = y
    return corner.place(tip, corner.point, corner.relativePoint, corner.x, corner.placedY, nativeAnchor, corner.relative)
end

-- place(tip, point, relativePoint, x, y, nativeAnchor, relative) anchors to `relative` (default UIParent). relativePoint defaults to point.
function Card.HoldCorner(tip, point, x, y, nativeAnchor, place, relative, relativePoint)
    local corner = corners[tip]
    if not corner then corner = {} corners[tip] = corner end
    corner.point, corner.x, corner.y, corner.place, corner.relative = point, x, y, place, relative or UIParent
    corner.top, corner.relativePoint = point == "TOPLEFT" or point == "TOPRIGHT" or point == "TOP", relativePoint or point
    return PlaceCorner(tip, corner, nativeAnchor)
end

-- A held first point proves ownership. Reposition only when its relative
-- anchor, the card's reach or the number of native points has changed.
function Card.ReachChanged(tip)
    local corner = corners[tip]
    if not corner then return end
    local point, parent, relative, x, y = Safety.Call(tip, "GetPoint", 1)
    if not (Safety.Public(point) and point == corner.point and Safety.Public(parent) and parent == corner.relative
        and Safety.Public(x) and Safety.Public(y) and type(x) == "number" and type(y) == "number"
        and math.abs(x - corner.x) < .01 and math.abs(y - corner.placedY) < .01) then
        corners[tip] = nil
        return
    end
    if NS.IsCombatLocked() and Safety.Read(tip, "IsProtected") ~= false then return end
    PlaceCorner(tip, corner, nil, Safety.Public(relative) and relative == corner.relativePoint)
end

-- Without a tint only the "title" frame has a color: in the others a tint in the title's color is a change too.
local function OutlineColor(view)
    local chrome = NS.TooltipChrome
    if chrome and chrome.Tint then
        local r, g, b = chrome.Tint(view.tip)
        if r then return r, g, b, borderMode == "suite" and "tint" or borderMode end
    end
    if borderMode == "title" then return view.header.r, view.header.g, view.header.b, borderMode end
    return nil, nil, nil, borderMode
end

function Card.TintChanged(tip)
    local view = views[tip]
    local outline = view and view.outline
    if not (outline and outline.top and outline.bottom and outline.frame:IsShown()
        and borderMode ~= "custom") then return end
    local r, g, b, mode = OutlineColor(view)
    if outline.r == r and outline.g == g and outline.b == b then return end
    outline.r, outline.g, outline.b = r, g, b
    Card.PaintOutline(outline, outline.top, outline.bottom, r, g, b, view.nativeTitle and cardShape or nil, mode)
end

local function Present(view, title, width, offset, changed, ratio)
    local tip, header, outline = view.tip, view.header, view.outline
    local frame = header.frame
    local level = Safety.Read(tip, "GetFrameLevel")
    if type(level) ~= "number" then Hide(view) return end
    local unified
    local left, right = 0, 0
    if offset ~= nil then
        unified = PaintBacking(view, title, level)
        if unified and cardBackingMode == "all" and width < MIN_CARD_WIDTH and not view.comparison and not HasComparison(tip) then
            left, right = HeaderInsets(tip, width, ratio)
        end
        if header.offset ~= offset or header.left ~= left or header.right ~= right then
            frame:ClearAllPoints()
            frame:SetPoint("BOTTOMLEFT", tip, "TOPLEFT", left, offset)
            frame:SetPoint("BOTTOMRIGHT", tip, "TOPRIGHT", right, offset)
            header.left, header.right = left, right
        end
        if frame:GetFrameLevel() ~= level + 8 then frame:SetFrameLevel(level + 8) end
        Card.SetUnifiedHeader(header, unified)
        NS.Surface.Shape(frame, unified and cardShape or nil, header.background)
        if not frame:IsShown() then frame:Show() end
    else
        if frame:IsShown() then frame:Hide() end
        Caption.Release(view)
        ReleaseBacking(view)
    end
    local bottom = unified and view.backing or tip
    local top = unified and bottom or offset ~= nil and frame or tip
    if outline.frame:GetFrameLevel() ~= level + 9 then outline.frame:SetFrameLevel(level + 9) end
    local r, g, b, mode = OutlineColor(view)
    if changed or outline.top ~= top or outline.bottom ~= bottom or not outline.frame:IsShown()
        or outline.r ~= r or outline.g ~= g or outline.b ~= b then
        outline.r, outline.g, outline.b = r, g, b
        Card.PaintOutline(outline, top, bottom, r, g, b, unified and cardShape or nil, mode)
    end
    header.offset = offset
    local fitAnchor
    if view.kind == UNIT then
        fitAnchor = unified and view.backing or nil
    else
        left, right = 0, 0
    end
    if view.vitalsBounds or fitAnchor or left ~= 0 or right ~= 0 then
        SetVitalsBounds(view, width, left, right, fitAnchor)
    end
    Card.ReachChanged(tip)
end

local function Paint(view, allowHidden, settled, data)
    local tip = view.tip
    local info, kind, link = PrimaryData(view, allowHidden, data)
    if not kind or (view.aurasOnly and kind ~= AURA) or not appliedStyle[spellLabels[kind] and SPELL or kind] then
        Hide(view)
        return
    end
    local title = _G[view.titleName]
    local text = Safety.Call(title, "GetText")
    local public = Safety.Public(text)
    if public and (type(text) ~= "string" or text == "") then Hide(view) return end
    local publicTitle = public and text or nil
    local key, ownerIcon, secretOwnerIcon
    if spellLabels[kind] and view.kind == kind and view.text == publicTitle and not view.titleDirty then
        key, ownerIcon, secretOwnerIcon = view.key, view.ownerIcon, view.secretOwnerIcon
    else
        key, ownerIcon = DataKey(tip, info, kind, link)
        secretOwnerIcon = not Safety.Public(ownerIcon)
    end
    local same = view.kind == kind and view.key == key and view.text == publicTitle
        and view.secretOwnerIcon == secretOwnerIcon
        and (secretOwnerIcon or view.ownerIcon == ownerIcon)
        and not (view.titleDirty and view.header.secretIcon and not secretOwnerIcon)
    local badge, caption
    if view.comparison then badge, caption = Caption.Read(tip) end
    local width, offset, ratio = HeaderRoom(tip, title, badge and Caption.Height or 0)
    if not width or not offset and same and not settled and view.header.frame:IsShown() then
        if settled or not same then
            Hide(view)
        elseif view.nativeTitle and Safety.Read(view.nativeTitle, "GetAlpha") ~= 0
            and not NS.Cosmetics.Fade(view.nativeTitle, view) then
            Hide(view)
        end
        return false
    end
    local changed = not same
    if nativeNames[kind] then
        local r, g, b
        if Setting("tint") then r, g, b = Safety.ReadColor(title, "GetTextColor") end
        sourceColor.r, sourceColor.g, sourceColor.b = r, g, b
        changed = changed or view.titleR ~= r or view.titleG ~= g or view.titleB ~= b
        view.titleR, view.titleG, view.titleB = r, g, b
    end
    if changed then
        local name, icon, label, level, quality = ReadData(kind, key, text, ownerIcon)
        view.kind, view.key, view.text = kind, key, publicTitle
        view.secretOwnerIcon = secretOwnerIcon
        view.ownerIcon = nil
        if not secretOwnerIcon then view.ownerIcon = ownerIcon end
        Card.Draw(view.header, name, icon, label, level, quality)
    elseif not public and (view.titleDirty or not view.secretTitle) then
        -- SetText accepts secret strings. Resend only for a new native build.
        view.header.title:SetText(text)
    end
    if not changed and view.titleDirty and secretOwnerIcon then
        view.header.icon:SetTexture(ownerIcon)
    end
    view.secretTitle, view.titleDirty = not public, false
    if badge == false or (offset and badge and not Caption.Paint(view, badge, caption, changed)) then offset = nil end
    if not badge then Caption.Release(view) end
    Present(view, title, width, offset, changed, ratio)
end

local function FinishVitalsClear(view)
    view.vitalsPending = nil
    view.vitals.FinishNativeClear(view.tip)
end

local function Flush(view)
    view.queued = false
    local refreshItem = view.refreshItem
    view.refreshItem = nil
    if view.vitalsPending then FinishVitalsClear(view) end
    if not active then return end
    if not view.ready then Hide(view)
    elseif view.retryLayout or refreshItem then Paint(view, false, true) end
end

local function QueueSettlement(view)
    if view.queued then return end
    view.queued = true
    C_Timer.After(0, view.flush)
end

local function RetryIfLayoutMissing(view, result)
    view.retryLayout = result == false
    if view.retryLayout then QueueSettlement(view) end
end

local function PaintNow(view)
    if not active then return end
    view.ready = true
    view.refreshItem = nil
    RetryIfLayoutMissing(view, Paint(view))
end

local function FinishComparison(tip)
    if not Safety.Public(tip) then return end
    local view = views[tip]
    if not view or not view.comparison or not view.ready or Safety.Read(tip, "IsShown") ~= true then return end
    if view.retryLayout then
        RetryIfLayoutMissing(view, Paint(view, false, true))
    elseif view.nativeTitle and not NS.Cosmetics.Fade(view.nativeTitle, view) then
        Hide(view)
    end
end

local function StyledHeader(tip)
    local view = views[tip]
    if view and view.header.frame:IsShown() then
        return view.header.frame, view.nativeComparison and Caption.Height or 0
    end
end

-- Native comparison rows and anchors are finalized after the item post-call.
local function OnComparisonsAnchored(manager, primaryShown, secondaryShown)
    if not NS.DB.enabled then return end
    local owner = Safety.Field(manager, "tooltip")
    if not Safety.Public(owner) or not owner or Safety.IsForbidden(owner) then return end
    local primary, secondary = ComparisonFrames(owner)
    if active and appliedStyle[ITEM] then
        Safety.Dispatch(FinishComparison, primary)
        Safety.Dispatch(FinishComparison, secondary)
        local ownerView = views[owner]
        if ownerView and ownerView.refreshItem and HasComparison(owner) then PaintNow(ownerView) end
    end
    ComparisonLayout.Update(manager, owner, primary, secondary, StyledHeader, primaryShown, secondaryShown)
end

function Card.HasVisibleHeader(tooltip)
    local view = views[tooltip or GameTooltip]
    return active and view and view.header.frame:IsShown()
end

local function Cleared(view)
    view.ready, view.retryLayout, view.nativeKind = false, false, nil
    view.refreshItem = nil
    view.vitalsPending = nil
    Hide(view)
end

local function NativeCleared(view)
    view.ready, view.retryLayout, view.nativeKind = false, false, nil
    view.refreshItem = nil
    if view.vitals and view.vitals.Enabled then view.vitalsPending = view.vitals.NativeCleared(view.tip) end
    if view.queued then return end
    -- ClearLines also runs during in-place rebuilds. A replacement title can
    -- take over in the same native call without dropping the visible art.
    if view.vitalsPending or active and (view.header.frame:IsShown() or view.outline.frame:IsShown()) then
        QueueSettlement(view)
    else
        Hide(view)
    end
end

local function RefitOwner(tip)
    local owner = Safety.Read(tip, "GetOwner")
    local view = owner and views[owner]
    if not view or view.comparison or not view.header.frame:IsShown() then return end
    local width = Safety.Read(owner, "GetWidth")
    if width and width < MIN_CARD_WIDTH then PaintNow(view) end
end

local function AddView(tip, titleName, aurasOnly, comparison)
    if not tip or Safety.IsForbidden(tip) then return end
    local header = Card.Create(tip)
    local unitVitals = not aurasOnly and not comparison and Vitals
    local view = { tip = tip, titleName = titleName, aurasOnly = aurasOnly, comparison = comparison,
        vitals = unitVitals, header = header, outline = Card.CreateOutline(tip) }
    views[tip] = view
    header.frame:Hide()
    view.flush = function() Flush(view) end
    tip:HookScript("OnHide", function()
        if unitVitals and unitVitals.Enabled then unitVitals.NativeHidden(tip) end
        Cleared(view)
        if comparison then RefitOwner(tip) end
    end)
    Safety.HookScript(tip, "OnShow", function()
        if unitVitals and unitVitals.Enabled then unitVitals.NativeShown(tip) end
        PaintNow(view)
        if comparison then RefitOwner(tip) end
    end)
    tip:HookScript("OnSizeChanged", function(_, width)
        if view.ready then PaintNow(view) end
        if unitVitals and unitVitals.Enabled then unitVitals.NativeResized(tip, width) end
    end)
    tip:HookScript("OnTooltipCleared", function() NativeCleared(view) end)
    return view
end

local function ComparisonView(tip, data)
    if tip ~= ShoppingTooltip1 and tip ~= ShoppingTooltip2
        and tip ~= ItemRefShoppingTooltip1 and tip ~= ItemRefShoppingTooltip2 then return end
    if not appliedStyle[ITEM] or type(data) ~= "table" or not canaccesstable(data)
        or not Safety.Public(data.type) or data.type ~= ITEM or NS.IsCombatLocked()
        or not Safety.CanCreateRegions(tip) or not rawequal(Safety.Read(tip, "GetPrimaryTooltipData"), data) then return end
    local name = Safety.Read(tip, "GetName")
    if type(name) == "string" then return AddView(tip, name .. "TextLeft1", nil, true) end
end

local function IsPrimaryBuild(tooltip, data)
    local primary = Safety.Call(tooltip, "GetPrimaryTooltipData")
    if Safety.Public(primary) and Safety.Public(data) then return data ~= nil and rawequal(primary, data) end
    -- When the contents are restricted, the public processing wrapper still
    -- distinguishes a primary build from appended spell or item details.
    local processing = Safety.Read(tooltip, "GetProcessingTooltipInfo")
    return type(processing) == "table" and rawequal(processing, Safety.Read(tooltip, "GetPrimaryTooltipInfo"))
end

-- The visible item already has its card. Repeated ClearLines/item post-calls
-- only need the final geometry pass when the public item and title stay put.
local function CanSettleSameItem(view, data)
    if not view.queued or view.comparison or view.retryLayout or view.kind ~= ITEM
        or not view.header.frame:IsShown() or type(view.key) ~= "string" or not view.text then return false end
    if not Safety.Public(data) or type(data) ~= "table" or not canaccesstable(data) then return false end
    if not Safety.Public(data.type) or data.type ~= ITEM then return false end
    local link = data.hyperlink
    if not Safety.Public(link) or link ~= view.key then return false end
    local title = _G[view.titleName]
    if not Safety.Public(title) or Safety.Read(title, "GetText") ~= view.text then return false end
    if view.nativeTitle then
        return title == view.nativeTitle and Safety.CanDecorate(title)
            and (Safety.Read(title, "GetAlpha") == 0 or NS.Cosmetics.Fade(title, view))
    end
    local chrome = NS.TooltipChrome
    return not unifiedCard or not chrome or not chrome.IsActive(view.tip)
end

local function NativePostCall(tooltip, data, kind)
    if not active and not (Vitals and Vitals.Enabled) or not Safety.Public(tooltip) then return end
    local view = views[tooltip]
    local vitalsEnabled = view and view.vitals and view.vitals.Enabled
    if not active and not vitalsEnabled then return end
    local updateVitals = vitalsEnabled and kind == UNIT
    if not active and not updateVitals and not (view and view.vitalsPending) then return end
    if view or updateVitals then
        if not IsPrimaryBuild(tooltip, data) then return end
        if updateVitals then Safety.Dispatch(view.vitals.Native, tooltip, data) end
        if view and view.vitalsPending then FinishVitalsClear(view) end
    else
        if not Safety.Public(data) then return end
        view = ComparisonView(tooltip, data)
    end
    if not active or not view then return end
    view.ready, view.nativeKind, view.titleDirty = true, kind, true
    view.refreshItem = kind == ITEM and CanSettleSameItem(view, data) or nil
    if not view.refreshItem then RetryIfLayoutMissing(view, Paint(view, true, nil, data)) end
    if view.header.frame:IsShown() then NS.TooltipChrome.SettleBackdrop(tooltip) end
end

local function PaintAll()
    for _, view in pairs(views) do
        view.titleDirty = true
        PaintNow(view)
    end
end

local function RegisterNative(kind)
    TooltipDataProcessor.AddTooltipPostCall(kind, function(tooltip, data)
        NativePostCall(tooltip, data, kind)
    end)
end

local function Install()
    if installed then return true end
    if not GameTooltip then return false end
    AddView(GameTooltip, "GameTooltipTextLeft1")
    AddView(BuffFrameTooltip, "BuffFrameTooltipTextLeft1", true)
    RegisterNative(ITEM)
    NS.Suite.TooltipLines.Reserve("Unit")
    for kind in pairs(nativeNames) do RegisterNative(kind) end
    for kind in pairs(spellLabels) do RegisterNative(kind) end
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", PaintAll)
    installed = true
    return true
end

local function RestoreTextAnchor(text, point)
    text:ClearAllPoints()
    text:SetPoint(unpack(point))
end
local function CreateCoreStyle(frame)
    local name, body = frame.name, frame.line2
    if not name or not body then return end
    local r, g, b, a = Safety.ReadColor(name, "GetTextColor")
    if not r then r, g, b, a = NS.Theme.GetColor("text") end
    local fill = frame:CreateTexture(nil, "ARTWORK", nil, -7)
    fill:SetColorTexture(1, 1, 1, 1)
    fill:SetPoint("TOPLEFT", 3, -3)
    fill:SetPoint("TOPRIGHT", -3, -3)
    fill:SetHeight(HEIGHT - 3)
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
    rule:SetHeight(1)
    local border = Card.CreateOutline(frame)
    border.frame:SetFrameLevel(frame:GetFrameLevel() + 1)
    return { fill = fill, headerMedia = {}, rule = rule, outline = border, name = name, body = body, height = frame:GetHeight(),
        titleAnchor = { name:GetPoint(1) }, bodyAnchor = { body:GetPoint(1) }, titleColor = { r, g, b, a } }
end

-- The custom panel already receives the title and details from Core, including
-- values sent directly to a native FontString. Style those regions in place.
local function PaintCorePanel()
    if not corePanel then return end
    local locked = NS.IsCombatLocked()
    if not Safety.CanCreateRegions(corePanel, not locked) then
        if locked then NS.CombatGate.RunOrDefer(PaintCorePanel, PaintCorePanel) end
        return
    end
    if not active or not appliedStyle[UNIT] then
        local style = panelStyle
        if not style or not style.applied then return end
        style.applied = false
        Palette.PaintHostBackdrop(corePanel, style, false)
        style.fill:Hide()
        style.rule:Hide()
        style.outline.frame:Hide()
        RestoreTextAnchor(style.name, style.titleAnchor)
        RestoreTextAnchor(style.body, style.bodyAnchor)
        style.name:SetTextColor(unpack(style.titleColor))
        corePanel:SetHeight(style.height)
        return
    end
    panelStyle = panelStyle or CreateCoreStyle(corePanel)
    local style = panelStyle
    if not style then return end
    style.applied = true
    local x, y = Setting("x"), Setting("y")
    local height = Card.HeaderHeight()
    style.name:ClearAllPoints()
    style.name:SetPoint("TOPLEFT", corePanel, "TOPLEFT", x, -7 + y)
    style.body:ClearAllPoints()
    style.body:SetPoint("TOPLEFT", corePanel, "TOPLEFT", 8, -height - 5)
    style.fill:SetHeight(height - 3)
    corePanel:SetHeight(style.height + height - 25)
    local hasPalette = Palette.PaintHostBackdrop(corePanel, style, true, Setting("borderMode") == "native")
    local r, g, b, a = Card.HeaderColor()
    NS.Surface.SetMediaTexture(style.fill, style.headerMedia, "header")
    if hasPalette and unifiedCard and not NS.Surface.MediaPath("header") then
        style.fill:SetVertexColor(r, g, b, a)
        style.fill:SetShown(a > 0)
    else
        local fr, fg, fb
        if hasPalette then fr, fg, fb = Palette.Color("fillColor")
        else fr, fg, fb = NS.Theme.GetColor("popup") end
        style.fill:SetVertexColor(fr + (r - fr) * a, fg + (g - fg) * a, fb + (b - fb) * a, 1)
        style.fill:Show()
    end
    if Setting("tint") then r, g, b = unpack(style.titleColor)
    else r, g, b = Palette.Title() end
    style.name:SetTextColor(r, g, b, 1)
    style.rule:SetColorTexture(Palette.Accent(r, g, b))
    style.rule:SetShown(Setting("rule"))
    Card.PaintOutline(style.outline, corePanel, corePanel, r, g, b)
end

local function ReceiveCorePanel(frame)
    corePanel = frame
    PaintCorePanel()
end

local function RefreshCorePanel()
    local wanted = active == true and appliedStyle[UNIT]
    if wanted ~= panelLinked then
        local host = NS.SuiteCore().HostBridge
        panelLinked = host.SetUnitFrameTooltipPanelStyler(wanted and ReceiveCorePanel or nil) == true and wanted
    end
    PaintCorePanel()
end

function Card.Refresh()
    local db = NS.DB
    if not db then return end
    unifiedCard = Setting("cardSurface") == "unified"
    borderMode = Setting("borderMode")
    cardBackingMode = borderMode == "native" and "fill" or "all"
    -- Only a card the Suite draws whole (its fill and edge) takes a shape; a native border stays square.
    cardShape = unifiedCard and cardBackingMode == "all" and Card.Shape() or nil
    appliedStyle[ITEM] = Card.TypeStyle("item") == "custom"
    appliedStyle[SPELL] = Card.TypeStyle("spell") == "custom"
    appliedStyle[UNIT] = Card.TypeStyle("unit") == "custom"
    local quest = Card.TypeStyle("quest") == "custom"
    if OBJECT then appliedStyle[OBJECT] = quest end
    if QUEST then appliedStyle[QUEST] = quest end
    local wanted = db.enabled and (appliedStyle[ITEM] or appliedStyle[SPELL] or appliedStyle[UNIT] or quest)
    local vitalsWanted = Vitals and Vitals.Refresh()
    local host = NS.SuiteCore().HostBridge
    local unitTip = (db.enabled and appliedStyle[UNIT] or vitalsWanted)
        and host and host.UnitFrameNativeTooltip()
    local bindUnitTip = unitTip and not views[unitTip]
    local installComparisonHook = db.enabled and not comparisonHooked
        and Safety.HasMethod(TooltipComparisonManager, "AnchorShoppingTooltips")
    if (installComparisonHook or (wanted or vitalsWanted) and not installed) and NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(Card, Card.Refresh)
        return
    end
    if installComparisonHook then
        hooksecurefunc(TooltipComparisonManager, "AnchorShoppingTooltips", OnComparisonsAnchored)
        comparisonHooked = true
    end
    if (wanted or vitalsWanted) and not installed then Install() end
    if bindUnitTip then
        if NS.IsCombatLocked() then
            NS.CombatGate.RunOrDefer(Card, Card.Refresh)
        elseif Safety.CanCreateRegions(unitTip) then
            local name = Safety.Read(unitTip, "GetName")
            if type(name) == "string" then AddView(unitTip, name .. "TextLeft1") end
        end
    end
    local previous = active
    active = wanted and installed == true
    if active then
        if not previous then
            events:RegisterEvent("PLAYER_REGEN_DISABLED")
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        PaintAll()
    else
        if previous then events:UnregisterAllEvents() end
        for _, view in pairs(views) do Cleared(view) end
    end
    RefreshCorePanel()
end

NS.Registry.AddListener(Card, function(_, domain)
    if domain == "typography" or domain == "color" or domain == "theme" or domain == "profile"
        or domain == "adapter" or domain == "tooltipStyle" then
        for _, view in pairs(views) do view.kind, view.key, view.text = nil, nil, nil end
        Card.Refresh()
    elseif domain == "tooltipMedia" then
        PaintCorePanel()
    end
end)
