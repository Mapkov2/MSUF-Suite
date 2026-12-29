local _, NS = ...

-- Placement for the owned Micro Bar (OwnedMicroBar.lua, which loads after
-- this file): MicroMenu's button grid and the native companions around it.
-- Like the rest of the owned bar it writes no Blizzard layout field; see the
-- OwnedMicroBar.lua header for why.
local Layout = {
    MAX_BUTTONS_PER_LINE = NS.MicroMenuMaxButtonsPerLine,
}
NS.OwnedMicroBarLayout = Layout

local Call, Invoke = NS.Safety.Call, NS.Safety.Invoke
local Public, Read = NS.Safety.Public, NS.Safety.Read
local HasMethod = NS.Safety.HasMethod
local IsSecretValue = issecretvalue
local function PublicNumber(value) return type(value) == "number" and Public(value) end
-- SharedXML utilities, loaded before any addon on every client.
local GridLayoutUtil = _G.GridLayoutUtil
local AnchorUtil = _G.AnchorUtil

local HELP_BUTTON_OFFSET = 25

-- The Micro Menu settings of the active profile.
function Layout.Settings()
    return NS.DB and NS.DB.icons and NS.DB.icons.microMenu
end

-- The owned bar runs only in the owned layout mode.
function Layout.IsOwnedMode(settings)
    return settings and settings.layoutMode == "owned"
end

local Clamp = NS.Clamp

-- A readable number from target:methodName(), or fallback.
function Layout.ReadNumber(target, methodName, fallback)
    local value = Call(target, methodName)
    if type(value) == "number" and Public(value) then return value end
    return fallback
end
local ReadNumber = Layout.ReadNumber

function Layout.PerLine(settings)
    return math.floor(Clamp(settings.buttonsPerLine, 1, Layout.MAX_BUTTONS_PER_LINE) + 0.5)
end
local PerLine = Layout.PerLine

-- Grid ------------------------------------------------------------------------------

-- One cached GridLayoutUtil layout and anchor: the owned settings rarely change.
local gridCache = {}

local function GridLayout(root, horizontal, stride, spacingX, spacingY, goingRight, goingUp)
    local cache = gridCache
    if cache.layout and cache.root == root and cache.horizontal == horizontal
        and cache.stride == stride and cache.spacingX == spacingX and cache.spacingY == spacingY
        and cache.goingRight == goingRight and cache.goingUp == goingUp then
        return cache.layout, cache.anchor
    end
    -- Same construction as GridLayoutFrameMixin.Layout: multipliers pick the
    -- growth direction and the anchor corner follows it.
    local xMultiplier = goingRight and 1 or -1
    local yMultiplier = goingUp and 1 or -1
    local layout
    if horizontal then
        layout = GridLayoutUtil.CreateStandardGridLayout(stride, spacingX, spacingY, xMultiplier, yMultiplier)
    else
        layout = GridLayoutUtil.CreateVerticalGridLayout(stride, spacingX, spacingY, xMultiplier, yMultiplier)
    end
    local anchorPoint
    if goingUp then
        anchorPoint = goingRight and "BOTTOMLEFT" or "BOTTOMRIGHT"
    else
        anchorPoint = goingRight and "TOPLEFT" or "TOPRIGHT"
    end
    cache.layout, cache.anchor = layout, AnchorUtil.CreateAnchor(anchorPoint, root, anchorPoint)
    cache.root, cache.horizontal, cache.stride = root, horizontal, stride
    cache.spacingX, cache.spacingY = spacingX, spacingY
    cache.goingRight, cache.goingUp = goingRight, goingUp
    return cache.layout, cache.anchor
end

-- ResizeLayoutMixin.Layout's size rule, measured instead of called: calling it
-- would write Blizzard's dirty flag from addon code.
local function FitToChildren(root, children)
    local scale = ReadNumber(root, "GetEffectiveScale", 1)
    if scale <= 0 then scale = 1 end
    local left, right, top, bottom
    for index = 1, #children do
        local x, y, width, height = Call(children[index], "GetScaledRect")
        -- The native getter returns one complete numeric rect or no rect.
        if type(x) ~= "number" or IsSecretValue and
            (IsSecretValue(x) or IsSecretValue(y) or IsSecretValue(width) or IsSecretValue(height)) then
            x, y, width, height = 1, 1, 1, 1
        else
            x, y, width, height = x / scale, y / scale, width / scale, height / scale
        end
        left = left and math.min(left, x) or x
        right = right and math.max(right, x + width) or x + width
        bottom = bottom and math.min(bottom, y) or y
        top = top and math.max(top, y + height) or y + height
    end
    if left then
        root:SetSize(right - left, top - bottom)
    else
        root:SetSize(1, 1)
    end
end

-- Anchors MicroMenu's layout children like GridLayoutFrameMixin.Layout would
-- with these parameters. Returns false without a stride or layout children.
local function PlaceGrid(root, horizontal, stride, spacingX, spacingY, goingRight, goingUp)
    if type(stride) ~= "number" then return false end
    local children = Call(root, "GetLayoutChildren")
    if type(children) ~= "table" then return false end
    if #children > 0 then
        local layout, anchor = GridLayout(root, horizontal, stride, spacingX, spacingY,
            goingRight, goingUp)
        GridLayoutUtil.ApplyGridLayout(children, anchor, layout)
    end
    FitToChildren(root, children)
    return true
end

-- Puts back Blizzard's own grid, read from its untouched fields. Its cached
-- layout still matches those fields, so Blizzard's next Layout keeps it.
function Layout.PlaceNativeGrid(root)
    return PlaceGrid(root, root.isHorizontal, root.stride, root.childXPadding,
        root.childYPadding, root.layoutFramesGoingRight, root.layoutFramesGoingUp)
end

local function OwnedGrowth(settings)
    local growth = settings.growth or "RIGHT_DOWN"
    return growth == "RIGHT_DOWN" or growth == "RIGHT_UP",
        growth == "RIGHT_UP" or growth == "LEFT_UP"
end

-- Places the owned grid; returns the owned orientation.
function Layout.LayoutButtons(root, settings)
    local horizontal = settings.orientation ~= "vertical"
    local spacing = math.floor(Clamp(settings.spacing, -8, 16) + 0.5)
    local goingRight, goingUp = OwnedGrowth(settings)
    PlaceGrid(root, horizontal, PerLine(settings), spacing, spacing, goingRight, goingUp)
    return horizontal
end

-- Shell -------------------------------------------------------------------------------
-- Also the Skinning preview's Micro Bar sample (SkinningPreviewSamples.lua).

local PORTRAIT_SPACE = 48
local PORTRAIT_LEFT_INSET = 9
local RULE_LEFT_INSET = 62
local FOREVER_RING = "Interface\\AddOns\\MSUF_Suite_Skin\\Media\\MicroMenu\\ForeverPortraitRing.tga"
local MIDNIGHT_RING = "Interface\\AddOns\\MSUF_Suite_Skin\\Media\\MicroMenu\\MidnightPortraitRing.tga"
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local PORTRAIT_MATERIALS = { forever = true, modern = true, midnightDark = true }
local PORTRAIT_ICON_STYLES = { bold = true, blizzardIcons = true }

-- The scale MicroMenuMixin:UpdateScale would give the owned size: its game
-- rule factor stays part of the result.
function Layout.OwnedScale(settings)
    local scale = Clamp(settings.scale, 0.50, 1.50)
    local factor = C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale)
    if type(factor) == "number" and factor ~= 0 then return scale * factor end
    return scale
end

-- The bar around a grid of this natural size: its width and height, the
-- grid's scale, the portrait's room at the left (0: no portrait) and the
-- largest scale that fits a fixed width (nil: automatic width).
function Layout.Shell(settings, gridWidth, gridHeight, buttonCount)
    local horizontal, perLine = settings.orientation ~= "vertical", PerLine(settings)
    local portrait = PORTRAIT_MATERIALS[settings.barMaterial] == true
        and PORTRAIT_ICON_STYLES[settings.iconStyle] == true
        and horizontal and (type(buttonCount) ~= "number" or perLine >= buttonCount)
    local portraitSpace = portrait and PORTRAIT_SPACE or 0
    local padding = math.floor(Clamp(settings.padding, 0, 16) + 0.5)
    local fixedWidth = horizontal and settings.layoutWidth or 0
    local scale, fitLimit = Layout.OwnedScale(settings), nil
    gridWidth = math.max(1, gridWidth)
    if fixedWidth > 0 then
        fitLimit = math.max(.5, (fixedWidth - padding * 2 - portraitSpace) / gridWidth)
        scale = math.min(scale, fitLimit)
    end
    local width = math.max(fixedWidth, math.max(1, gridWidth * scale) + padding * 2 + portraitSpace)
    local height = math.max(1, gridHeight * scale) + padding * 2
    if portrait and settings.barMaterial == "forever" then
        -- Native button hit boxes are taller than our visible 32px plates.
        -- Size the owned shell to the artwork so its frame stays compact.
        height = math.max(42, Clamp(settings.buttonSize, 20, 32) * scale + padding * 2 + 2)
    end
    return width, height, scale, portraitSpace, fitLimit
end

-- The bar's portrait, its ring and the rules above and below, all hidden.
function Layout.CreatePortrait(bar)
    local portrait = bar:CreateTexture(nil, "OVERLAY", nil, 2)
    portrait:SetSize(44, 44)
    portrait:SetPoint("LEFT", bar, "LEFT", PORTRAIT_LEFT_INSET, 0)
    local mask = bar:CreateMaskTexture(nil, "ARTWORK")
    mask:SetTexture(PORTRAIT_MASK)
    mask:SetAllPoints(portrait)
    portrait:AddMaskTexture(mask)
    local ring = bar:CreateTexture(nil, "OVERLAY", nil, 3)
    ring:SetTexture(FOREVER_RING)
    ring:SetSize(54, 54)
    ring:SetPoint("CENTER", portrait, "CENTER")
    local topRule = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    topRule:SetPoint("TOPLEFT", bar, "TOPLEFT", RULE_LEFT_INSET, -1)
    topRule:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, -1)
    topRule:SetHeight(1)
    local bottomRule = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    bottomRule:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", RULE_LEFT_INSET, 1)
    bottomRule:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -4, 1)
    bottomRule:SetHeight(1)
    portrait:Hide()
    ring:Hide()
    topRule:Hide()
    bottomRule:Hide()
    return portrait, ring, topRule, bottomRule
end

function Layout.PaintPortrait(settings, shown, portrait, ring, topRule, bottomRule)
    portrait:SetShown(shown)
    ring:SetShown(shown)
    -- The rules are part of the bar frame.
    topRule:SetShown(shown and settings.barFrame ~= false)
    bottomRule:SetShown(shown and settings.barFrame ~= false)
    if not shown then return end

    local barMaterial = settings.barMaterial
    ring:SetTexture(barMaterial == "forever" and FOREVER_RING or MIDNIGHT_RING)
    ring:SetDesaturated(barMaterial == "midnightDark")
    if barMaterial == "midnightDark" then
        ring:SetVertexColor(0.84, 0.85, 0.82, 1)
    else
        ring:SetVertexColor(1, 1, 1, 1)
    end
    local r, g, b, a = NS.Theme.GetColor("microBarBorder")
    topRule:SetColorTexture(r, g, b, a * 0.82)
    bottomRule:SetColorTexture(r, g, b, a * 0.52)
end

-- Companions --------------------------------------------------------------------------

-- left, bottom: which screen quadrant holds the frame's center. Without a
-- readable center the saved anchor decides, as it will once the bar is placed.
local function Quadrant(frame, settings)
    local frameX, frameY = Call(frame, "GetCenter")
    local screenX, screenY = Call(UIParent, "GetCenter")
    if type(frameX) == "number" and type(frameY) == "number"
        and type(screenX) == "number" and type(screenY) == "number"
        and Public(frameX) and Public(frameY) and Public(screenX) and Public(screenY) then
        return frameX < screenX, frameY < screenY
    end
    local point = tostring(settings.layoutPoint or "BOTTOMRIGHT")
    local left = point:find("LEFT", 1, true) ~= nil
    local bottom = point:find("BOTTOM", 1, true) ~= nil
    if not left and point:find("RIGHT", 1, true) == nil then
        left = (tonumber(settings.layoutX) or 0) <= 0
    end
    if not bottom and point:find("TOP", 1, true) == nil then
        bottom = (tonumber(settings.layoutY) or 0) <= 0
    end
    return left, bottom
end

-- The first and last native button by layoutIndex, hidden ones included,
-- exactly as MicroMenuMixin:GetEdgeButton collects them.
local function EdgeButtons(buttons, ...)
    -- Retail AddButton assigns consecutive indices in addedButtons order.
    -- Verify the live children too: RefreshButtons can reparent them in a different order.
    local count = select("#", ...)
    if count > 0 and type(buttons) == "table" and Public(buttons) and #buttons == count then
        local first, last = ..., select(count, ...)
        local start, finish = buttons[1], buttons[count]
        if Public(first) and Public(last) and Public(start) and Public(finish) and first == start and last == finish then
            local low, high = first.layoutIndex, last.layoutIndex
            if Public(low) and Public(high) and low == 1 and high == count then return first, last end
        end
    end
    local secret = IsSecretValue
    local first, last, firstIndex, lastIndex
    for index = 1, count do
        local child = select(index, ...)
        local layoutIndex = (not secret or not secret(child)) and child.layoutIndex
        if type(layoutIndex) == "number" and (not secret or not secret(layoutIndex)) then
            if not first or layoutIndex < firstIndex then first, firstIndex = child, layoutIndex end
            if not last or layoutIndex > lastIndex then last, lastIndex = child, layoutIndex end
        end
    end
    return first, last
end

-- MicroMenuMixin:UpdateHelpTicketButtonAnchor with the owned orientation:
-- the ticket button sits above/below the button on the outer screen edge.
local function AnchorHelpButton(root, horizontal, left, bottom)
    local help = HelpOpenWebTicketButton
    if not help then return end
    local first, last = EdgeButtons(root.addedButtons, root:GetChildren())
    if not first then return end
    local firstX, firstY = Call(first, "GetCenter")
    local lastX, lastY = Call(last, "GetCenter")
    local edge
    if horizontal then
        if not (PublicNumber(firstX) and PublicNumber(lastX)) then return end
        if left then
            edge = firstX > lastX and first or last
        else
            edge = firstX < lastX and first or last
        end
    else
        if not (PublicNumber(firstY) and PublicNumber(lastY)) then return end
        if bottom then edge = firstY > lastY and first or last
        else edge = firstY < lastY and first or last end
    end
    help:SetPoint("CENTER", edge, "CENTER", 0, bottom and HELP_BUTTON_OFFSET or -HELP_BUTTON_OFFSET)
end

-- Match MicroMenuMixin:Layout. On 12.2 and Forever a generic GetPosition
-- can coexist with the quadrant API and does not return the expected enum.
local function ContainerPosition(container)
    if container and FrameUtil.GetScreenQuadrant and FrameUtilQuadrantEnum then
        return FrameUtil.GetScreenQuadrant(container)
    end
    -- Earlier Retail builds use MicroMenuPositionEnum.
    if HasMethod(container, "GetPosition") then
        return container:GetPosition()
    end
end
Layout.ContainerPosition = ContainerPosition

local function HelpQuadrant(position, container, bar, settings)
    local quadrants = FrameUtil.GetScreenQuadrant and FrameUtilQuadrantEnum
    if quadrants and position ~= nil then
        -- The native result includes the container scale.
        local left = position == quadrants.BottomLeft or position == quadrants.TopLeft
        local bottom = position == quadrants.BottomLeft or position == quadrants.BottomRight
        if left or bottom or position == quadrants.TopRight then return left, bottom end
    end
    return Quadrant(_G.MicroMenuPositionEnum and bar or container, settings)
end

-- Stands in for the queue eye in Blizzard's own UpdateDefaultAnchor. The Edit
-- Mode SetPoint and ClearAllPoints on the eye write EditModeManagerFrame's
-- anchor flag, which addon code must not do; the base setters only place it.
local EyePlacer = {
    IsInDefaultPosition = function() return true end,
    GetScale = function() return QueueStatusButton:GetScale() end,
    ClearAllPoints = function() QueueStatusButton:ClearAllPointsBase() end,
    SetPoint = function(_, ...) QueueStatusButton:SetPointBase(...) end,
}

local function AnchorQueue(root, position, horizontal)
    if position == nil then return end
    local eye = _G.QueueStatusButton
    if type(root.UpdateQueueStatusAnchors) == "function" then
        -- Retail before 12.1.7: the menu's Layout anchors the eye.
        Invoke(eye, "UpdatePosition", position, horizontal)
        Invoke(_G.QueueStatusFrame, "UpdatePosition", position, horizontal)
    elseif not NS.Client.isForever and Read(eye, "GetParent") == UIParent and Read(eye, "IsInDefaultPosition") then
        -- Since then only Edit Mode passes do, by the menu's parent. The same
        -- rule here keeps the eye where the next pass puts it. Forever's eye
        -- belongs to the minimap; so does one the Suite Minimap holds.
        eye.UpdateDefaultAnchor(EyePlacer)
    end
end

local function ContainerAndPosition()
    local container = _G.MicroMenuContainer
    local position = ContainerPosition(container)
    if not Public(position) then position = nil end
    return container, position
end

function Layout.AnchorQueueStatus(root, horizontal)
    local _, position = ContainerAndPosition()
    AnchorQueue(root, position, horizontal)
end

-- MicroMenuMixin:Layout re-anchors the framerate text, and before 12.1.7 the
-- queue eye, around Blizzard's Edit Mode container using MicroMenu's
-- orientation. Their own UpdatePosition APIs take the orientation, so pass the
-- owned one. Queue and FPS stay with that container by native contract; the
-- help button follows the owned bar (earlier Retail) or the container
-- quadrant, as the native Layout used to place it.
function Layout.AnchorCompanions(root, settings, horizontal, bar, queueHandled)
    local container, position = ContainerAndPosition()
    if position ~= nil then
        if not queueHandled then AnchorQueue(root, position, horizontal) end
        local defaultPosition = EditModeSystemMixin.IsInDefaultPosition(container)
        Invoke(_G.FramerateFrame, "UpdatePosition", position, horizontal, defaultPosition)
    end
    local left, bottom = HelpQuadrant(position, container, bar, settings)
    AnchorHelpButton(root, horizontal, left, bottom)
end

return Layout
