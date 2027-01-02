local _, NS = ...

-- Use Suite material and hover/pressed states for the owned map grip.
local Chrome = {}
NS.WindowControlChrome = Chrome
local Safety, Policy = NS.Safety, NS.WindowControlPolicy
local WindowGrip = NS.SuiteCore().WindowGrip
local function PublicNumber(value) return Safety.Public(value) and type(value) == "number" end
local fills = setmetatable({}, { __mode = "k" })

function Chrome.Parent(state)
    -- WorldMap's root can be LOW while its border and quest log are HIGH.
    -- Inherit the visible border's strata without changing native frames.
    if state.name == "WorldMapFrame" then
        local border = Safety.Field(state.frame, "BorderFrame")
        if Safety.CanDecorate(border, not NS.IsCombatLocked()) and Safety.Read(border, "GetParent") == state.frame then return border end
    end
    return state.frame
end

function Chrome.Level(state)
    local parent = Chrome.Parent(state)
    local level = parent:GetFrameLevel()
    -- Native portrait chrome is raised independently on both clients.
    local borderLevel = Safety.Read(Safety.Field(parent, "NineSlice"), "GetFrameLevel")
    if type(borderLevel) == "number" then level = math.max(level, borderLevel) end
    return level
end

-- Footer actions and native resize handles retain their own hit rectangles.
local outsideGrips = {
    ProfessionsFrame = true, ModelPreviewFrame = true, EventTrace = true, OpacityFrame = true,
    ChatConfigFrame = true, HelpFrame = true, CooldownViewerSettings = true,
    ColorPickerFrame = true, ScriptErrorsFrame = true, ClickBindingFrame = true, QuestFrame = true,
    MailFrame = true, OpenMailFrame = true, ClassTrainerFrame = true, CollectionsJournal = true,
}

function Chrome.Footprint(state)
    local bounds = state.suiteBounds
    if bounds then
        local width, height = Safety.Read(state.frame, "GetWidth"), Safety.Read(state.frame, "GetHeight")
        return math.max(0, bounds.width - (width or bounds.width)), math.max(0, bounds.height - (height or bounds.height)), 0
    end
    if state.inventory and state.name ~= "BankFrame" then return 0, 0, 8 end
    local outside = outsideGrips[state.name] or state.inventory
    return NS.WindowControlPolicy.ExteriorWidth(state, (outside or state.name == "WorldMapFrame") and 21 or 0),
        outside and 21 or 0, state.inventory and state.name ~= "BankFrame" and 18 or 0
end

local function ExteriorGrip(grip, state)
    local frame = state.frame
    local ratio = NS.WindowControlPolicy.ScreenRatio(frame)
    local right, bottom = Safety.Read(frame, "GetRight"), Safety.Read(frame, "GetBottom")
    local topSide = ratio and type(bottom) == "number" and (bottom - 21) * ratio < 0
    if state.name == "HelpFrame" and not topSide then
        Policy.Anchor(grip, "TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        return
    end
    if NS.Client.isForever and state.name == "ProfessionsFrame" and not topSide then
        -- Dock under the lower border. Camelot's Create button starts at y=7,
        -- and the profession tabs sit beyond the right edge.
        Policy.Anchor(grip, "TOPRIGHT", frame, "BOTTOMRIGHT", 0, 3)
        return
    end
    local uiWidth = UIParent:GetWidth()
    local leftSide = ratio and type(right) == "number" and PublicNumber(uiWidth) and (right + 21) * ratio > uiWidth
    local corner = (topSide and "TOP" or "BOTTOM") .. (leftSide and "LEFT" or "RIGHT")
    local point = (topSide and "BOTTOM" or "TOP") .. (leftSide and "RIGHT" or "LEFT")
    Policy.Anchor(grip, point, frame, corner, leftSide and -1 or 1, topSide and 1 or -1)
end

-- The day grid fills both lower corners. Only dock outside with known clearance.
local function CalendarGrip(grip, frame)
    local right = Safety.Read(frame, "GetRight")
    local ratio, width = Policy.ScreenRatio(frame), UIParent:GetWidth()
    local edge = ratio and PublicNumber(width) and width / ratio
    -- A parked window can retain its old horizontal offset after a resize.
    if edge and type(right) == "number" and right <= edge then
        local bottom = Safety.Read(frame, "GetBottom")
        if type(bottom) == "number" and bottom >= 21 then
            return Policy.Anchor(grip, "TOPRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        end
        -- The detail starts 24 down and the title drag starts 50 in.
        if right + 21 <= edge then
            return Policy.Anchor(grip, "TOPLEFT", frame, "TOPRIGHT", 1, -1)
        end
    end
    local left = Safety.Read(frame, "GetLeft")
    local x = edge and type(left) == "number" and math.min(1, edge - left - 20) or 1
    Policy.Anchor(grip, "TOPLEFT", frame, "TOPLEFT", x, -1)
end

local function BagHandleEdge(state)
    local ratio = NS.WindowControlPolicy.ScreenRatio(state.frame)
    local top, uiHeight = Safety.Read(state.frame, "GetTop"), UIParent:GetHeight()
    local below = ratio and type(top) == "number" and PublicNumber(uiHeight) and (top + 8) * ratio > uiHeight
    return below and "BOTTOM" or "TOP", below and -7 or 1
end

local function BankGrip(grip, frame)
    -- The Forever bank panel is narrower than its outer frame. Inset the
    -- grip from the visible corner and clear the money row, which ends at 28.
    local panel = Safety.Field(frame, "BankPanel") or frame
    local x, y = -5, 30
    local ratio = NS.WindowControlPolicy.ScreenRatio(frame)
    local right, bottom = Safety.Read(panel, "GetRight"), Safety.Read(panel, "GetBottom")
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if ratio and PublicNumber(right) and PublicNumber(bottom) and PublicNumber(width) and PublicNumber(height) then
        x = math.min(width / ratio - right, math.max(x, grip:GetWidth() - right))
        y = math.max(-bottom, math.min(y, height / ratio - bottom - grip:GetHeight()))
    end
    Policy.Anchor(grip, "BOTTOMRIGHT", panel, "BOTTOMRIGHT", x, y)
end

-- Every placement below writes only a changed anchor (Policy.Anchor).
function Chrome.PlaceGrip(grip, state)
    if state.inventory and state.name ~= "BankFrame" then
        local edge, offset = BagHandleEdge(state)
        grip:SetSize(20, 6)
        Policy.Anchor(grip, "BOTTOMRIGHT", state.frame, edge .. "RIGHT", -8, offset)
    elseif state.name == "BankFrame" then
        BankGrip(grip, state.frame)
    elseif state.name == "WorldMapFrame" then
        -- Clear quest scrolling and keep the grip above a maximized map's bottom edge.
        Policy.Anchor(grip, "BOTTOMLEFT", state.frame, "BOTTOMRIGHT", 1, 3)
        grip:SetClampedToScreen(true)
    elseif state.name == "CalendarFrame" then
        CalendarGrip(grip, state.frame)
    elseif outsideGrips[state.name] or state.inventory then
        -- Flip the exterior corner at screen edges; never clamp onto native input.
        ExteriorGrip(grip, state)
    else
        Policy.Anchor(grip, "BOTTOMRIGHT", state.frame, "BOTTOMRIGHT", -3, 3)
    end
end

function Chrome.PlaceTitleDrag(strip, state)
    local frame = state.frame
    if state.inventory and state.name ~= "BankFrame" then
        -- Native bag titles route portrait-menu clicks over their entire area.
        local edge, offset = BagHandleEdge(state)
        Policy.AnchorPair(strip, "BOTTOMLEFT", frame, edge .. "LEFT", 50, offset, "BOTTOMRIGHT", frame, edge .. "RIGHT", -34, offset)
        strip:SetHeight(6)
        if not fills[strip] then Chrome.PaintControl(strip, "buttonFill") end
    elseif state.name == "OpacityFrame" then
        -- This native popup is only 80 wide; its slider starts 35 below the top.
        Policy.AnchorPair(strip, "TOPLEFT", frame, "TOPLEFT", 4, -3, "TOPRIGHT", frame, "TOPRIGHT", -4, -3)
        strip:SetHeight(20)
    elseif state.name == "CalendarFrame" then
        -- Leave the centered month and its two 32-wide arrows clickable.
        Policy.AnchorPair(strip, "TOPLEFT", frame, "TOPLEFT", 50, -1, "TOPRIGHT", frame, "TOP", -114, -1)
        strip:SetHeight(24)
    else
        local inset = -math.max(110, state.captionInset or 0)
        Policy.AnchorPair(strip, "TOPLEFT", frame, "TOPLEFT", 50, -1, "TOPRIGHT", frame, "TOPRIGHT", inset, -1)
        strip:SetHeight(24)
    end
end

local grips = setmetatable({}, { __mode = "k" })
local GRIP_SPEC = { role = "button", radius = 4, inset = 1, forceEdge = true }

function Chrome.RecolorGrip(grip)
    local lines = grips[grip]
    if not lines then return end
    local r, g, b, a = NS.Theme.GetColor("text")
    for index = 1, #lines do lines[index]:SetColorTexture(r, g, b, a * 0.8) end
end

-- The minimize button and the restore tab are our own frames too: painted
-- from the theme, and painted again after a look, colour or profile change.
function Chrome.RecolorControl(control)
    local fill = fills[control]
    if not fill then return end
    local r, g, b, a = NS.Theme.GetColor(fill.role)
    if NS.Theme.IsSolidScope("windows") then a = 1 end
    fill.background:SetColorTexture(r, g, b, a)
    if fill.label then fill.label:SetTextColor(NS.Theme.GetColor("text")) end
end

function Chrome.PaintControl(control, role, label)
    local background = control:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    fills[control] = { background = background, role = role, label = label }
    Chrome.RecolorControl(control)
end

function Chrome.StyleGrip(grip)
    NS.Surface.SkinOwnedButton(grip, GRIP_SPEC)
    local lines = grips[grip]
    if not lines then
        lines = {}
        grips[grip] = lines
        for index = 1, 2 do
            local line = grip:CreateLine(nil, "OVERLAY", nil, 1)
            line:SetThickness(1)
            local span = index * 4
            line:SetStartPoint("BOTTOMRIGHT", grip, -5 - span, 5)
            line:SetEndPoint("BOTTOMRIGHT", grip, -5, 5 + span)
            lines[index] = line
        end
    end
    Chrome.RecolorGrip(grip)
    return lines
end

function Chrome.StyleWindowGrip(grip, name)
    local original
    if name == "WorldMapFrame" or name == "BankFrame" then
        original = Chrome.StyleGrip(grip)
    else
        grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    end
    if WindowGrip then WindowGrip.Bind(grip, original) end
end

function Chrome.SetGripStyle(style)
    if NS.IsCombatLocked() or not Safety.Public(style) or WindowGrip.Normalize(style) ~= style then return false end
    if NS.DB.windowControls.gripStyle == style then return true end
    NS.DB.windowControls.gripStyle = style
    return NS.Registry.NotifyListeners("windowGrip", "gripStyle")
end

if WindowGrip then
    NS.Registry.AddListener(Chrome, function(_, domain)
        if domain == "windowGrip" or domain == "profile" or domain == "theme" or domain == "color" then
            NS.Registry.QueueJob(WindowGrip.Refresh)
        end
    end)
end

local function TitleRegion(frame)
    local title = Safety.Call(frame, "GetTitleText")
    if Safety.Public(title) and title then return title end
    return Safety.Field(Safety.Field(frame, "TitleContainer"), "TitleText")
end
-- The text a caption fits around (true without a title, nil while unreadable).
local function CaptionTitle(frame)
    local region = TitleRegion(frame)
    if not Safety.Public(region) then return nil end
    if region == nil then return true end
    return Safety.Read(region, "GetText"), region
end

function Chrome.Title(state)
    local text = Safety.Read(TitleRegion(state.frame), "GetText")
    -- Forever's outer container has no title region; all three child panes
    -- use this same localized native caption.
    if state.name == "LFGParentFrame" then text = NS.Safety.Field(_G, "LFG_TITLE") end
    if type(text) == "string" and text ~= "" then return text end
    return (state.name:gsub("Frame$", ""):gsub("(%l)(%u)", "%1 %2"))
end
local captionArt = setmetatable({}, { __mode = "k" })
local function NewCaptionBars()
    local caption = NS.SuiteCore().WindowCaption
    return caption.NewBars and caption.NewBars() or {}
end
local function PaintCaption(button, refreshGlyph)
    local art = captionArt[button]
    local caption = NS.SuiteCore().WindowCaption
    if refreshGlyph then caption.UpdateGlyph(button, art) end
    local active = not art.disabled and (art.hover or art.down)
    local r, g, b, a = NS.Theme.GetColor(art.disabled and "disabled" or "text")
    -- Windows' close cell turns red under the pointer, its cross white.
    if art.kind == "close" and active then r, g, b, a = 1, 1, 1, 1 end
    if caption.PaintGlyph then
        caption.PaintGlyph(art.bars, r, g, b, a)
    else
        for _, texture in ipairs(art.bars) do texture:SetColorTexture(r, g, b, a) end
    end
    if art.kind == "close" then
        r, g, b = NS.Theme.GetColor("danger")
        a = active and (art.down and 1 or 0.85) or 0
    else
        r, g, b = 1, 1, 1
        a = active and (art.down and 0.17 or 0.10) or 0
    end
    if not (Safety.Public(r) and Safety.Public(g) and Safety.Public(b) and Safety.Public(a)) then
        art.fillR = nil
        art.fill:SetColorTexture(r, g, b, a)
    elseif art.fillR ~= r or art.fillG ~= g or art.fillB ~= b or art.fillA ~= a then
        art.fill:SetColorTexture(r, g, b, a)
        art.fillR, art.fillG, art.fillB, art.fillA = r, g, b, a
    end
end
Chrome.PaintActionCell = PaintCaption
local function LayoutCaption(button, kind)
    local art = captionArt[button]
    art.kind = kind
    NS.SuiteCore().WindowCaption.UpdateGlyph(button, art, true)
    PaintCaption(button)
end

local function CaptionEnter(button)
    captionArt[button].hover = true
    PaintCaption(button)
end

local function CaptionLeave(button)
    local art = captionArt[button]
    art.hover, art.down = nil, nil
    PaintCaption(button)
end

local function CaptionDown(button)
    captionArt[button].down = true
    PaintCaption(button)
end

local function CaptionUp(button)
    captionArt[button].down = nil
    PaintCaption(button)
end

function Chrome.Control(button, kind, offset, disabled)
    button:SetSize(22, 22)
    button:SetFrameLevel(button:GetParent():GetFrameLevel() + offset)
    local fill = button:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(button)
    captionArt[button] = { fill = fill, bars = NewCaptionBars(), disabled = disabled }
    LayoutCaption(button, kind)
    if disabled then
        button:EnableMouse(false)
    else
        button:SetScript("OnEnter", CaptionEnter)
        button:SetScript("OnLeave", CaptionLeave)
        button:SetScript("OnMouseDown", CaptionDown)
        button:SetScript("OnMouseUp", CaptionUp)
        button:SetScript("OnHide", CaptionLeave)
    end
    return captionArt[button]
end
local function TitleRight(frame, scale)
    local title = TitleRegion(frame)
    local width, right = Safety.Read(title, "GetStringWidth"), Safety.Read(title, "GetRight")
    local titleScale = Safety.Read(title, "GetEffectiveScale") or scale
    if not width or not right then return 0 end
    local justify = Safety.Read(title, "GetJustifyH")
    if justify == "LEFT" then
        right = (Safety.Read(title, "GetLeft") or right) + width
    elseif justify == "CENTER" then
        right = (Safety.Read(title, "GetCenter") or right) + width / 2
    end
    return right * titleScale / scale
end

-- Only the public widget type survives a layout pass.
local obstacleButtons = setmetatable({}, { __mode = "k" })
local AnySecret = hasanysecretvalues
local IsSecret = issecretvalue
local function CaptionObstacle(state, scale, right, low, high, ...)
    if AnySecret and AnySecret(...) then return right, nil end
    local obstacle, titleLimit = 0, right
    for index = 1, select("#", ...) do
        local child = select(index, ...)
        if not AnySecret and IsSecret and IsSecret(child) then return right, nil end
        if child ~= state.close and child ~= state.minimize and child ~= state.maximize then
            local button = obstacleButtons[child]
            if button == nil then
                local kind = Safety.Read(child, "GetObjectType")
                if kind then
                    button = kind == "Button" or kind == "CheckButton"
                    obstacleButtons[child] = button
                end
            end
            if button and Safety.Read(child, "IsShown") then
                local top, bottom = Safety.ReadPair(child, "GetTop", "GetBottom")
                local childScale = Safety.Read(child, "GetEffectiveScale")
                local ratio = childScale and childScale / scale
                if top and bottom and ratio and bottom * ratio < high and top * ratio > low then
                    local x, left = Safety.ReadPair(child, "GetRight", "GetLeft")
                    if x and left and left * ratio < right then
                        obstacle = math.max(obstacle, x * ratio + 2)
                        if x * ratio >= (state.captionLeft or 0) then titleLimit = math.min(titleLimit, left * ratio) end
                    end
                end
            end
        end
    end
    return obstacle, titleLimit
end

-- Uniform cells scale with the panel and clamp the X inside its right edge.
-- Blizzard keeps the close and size clicks while our cells cover their art.
function Chrome.CaptionSize(state, collected, ...)
    local frame, close = state.frame, state.close
    if not close or not Safety.Read(close, "IsShown") then return nil, nil, 0 end
    if not collected then return Chrome.CaptionSize(state, true, Safety.Call(frame, "GetChildren")) end
    local left, top = Safety.ReadPair(frame, "GetLeft", "GetTop")
    local frameWidth, scale = Safety.ReadPair(frame, "GetWidth", "GetEffectiveScale")
    local closeScale = Safety.Read(close, "GetEffectiveScale")
    local closeLeft, closeTop = Safety.ReadPair(close, "GetLeft", "GetTop")
    local closeWidth, closeHeight = Safety.ReadPair(close, "GetWidth", "GetHeight")
    if not left or not top or not frameWidth or not scale or scale <= 0 or not closeScale or not closeLeft
        or not closeTop or not closeWidth or not closeHeight then return end
    local ratio = closeScale / scale
    local right = left + frameWidth
    closeLeft, closeTop = closeLeft * ratio, closeTop * ratio
    local closeRight, closeBottom = math.min(closeLeft + closeWidth * ratio, right - 1), closeTop - closeHeight * ratio
    if closeLeft >= right then return nil, nil, 0 end
    -- A footer Close action is no caption X (no room: minimize stays alone).
    if closeTop > top + 6 or closeBottom < top - 40 or closeHeight * ratio < 16 then return end
    closeTop = math.min(closeTop, top - 1)
    local width, height = math.min(30, closeRight - closeLeft), math.min(26, closeTop - closeBottom)
    if width < 14 or height < 14 then return nil, nil, 0 end
    local cellLeft, low = closeRight - width, closeTop - height
    state.captionLeft = left + frameWidth / 2
    local obstacle, limit = CaptionObstacle(state, scale, cellLeft, low, closeTop, ...)
    local closeParent = Safety.Read(close, "GetParent")
    if closeParent and closeParent ~= frame then
        local edge, start = CaptionObstacle(state, scale, cellLeft, low, closeTop, Safety.Call(closeParent, "GetChildren"))
        obstacle, limit = math.max(obstacle, edge), limit and start and math.min(limit, start)
    end
    state.captionX, state.captionY = closeRight - right, closeTop - top
    local room = cellLeft - math.max(left + 54, TitleRight(frame, scale) + 6, obstacle)
    return width, height, room, right - cellLeft + width * 2 + 4, limit, right, scale
end
local PlaceMinimize
function Chrome.SyncMinimize(state)
    if not state.minimize then return end
    local art = captionArt[state.minimize]
    local policy = NS.WindowControlPolicy
    local disabled = NS.IsCombatLocked() and (policy.NeedsPark(state) or policy.CanNativeMinimize(state))
    if (art.disabled == true) == disabled then return end
    art.disabled = disabled
    state.minimize:EnableMouse(not disabled)
    PaintCaption(state.minimize)
    if disabled then NS.CombatGate.RunOrDefer("windowControls:captions", NS.WindowControls.Refresh) end
end

-- Drawn cells over Blizzard's own buttons have no mouse of their own: the
-- native button's hover and press paint them.
local drivers = setmetatable({}, { __mode = "k" })
local cellStates = setmetatable({}, { __mode = "k" })
local function DriveEnter(button)
    local cell = drivers[button]
    if not cell then return end
    CaptionEnter(cell)
    local state = cellStates[cell]
    if state and state.settle and cell:IsShown() and (Safety.Read(button, "GetAlpha") or 0) ~= 0 then
        state.settle("hover")
    end
end
local function DriveLeave(button) if drivers[button] then CaptionLeave(drivers[button]) end end
local function DriveDown(button) if drivers[button] then CaptionDown(drivers[button]) end end
local function DriveUp(button) if drivers[button] then CaptionUp(drivers[button]) end end
local function Drive(button, cell)
    if not Safety.Public(button) or drivers[button] == cell or not Safety.HasMethod(button, "HookScript") then return end
    if drivers[button] == nil then
        button:HookScript("OnEnter", DriveEnter)
        button:HookScript("OnLeave", DriveLeave)
        button:HookScript("OnMouseDown", DriveDown)
        button:HookScript("OnMouseUp", DriveUp)
    end
    drivers[button] = cell
end

local function DrawnCell(state, key)
    local cell = state[key]
    if cell then return cell end
    cell = Safety.CreateChildFrame("Frame", Chrome.Parent(state))
    local fill = cell:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(cell)
    captionArt[cell] = { fill = fill, bars = NewCaptionBars() }
    cellStates[cell] = state
    state[key] = cell
    return cell
end

local NativeArt = NS.WindowControlNativeArt
local FadeNative, RestoreNative, FadeSockets = NativeArt.Fade, NativeArt.Restore, NativeArt.FadeSockets
local NativeShown, Report = NativeArt.Shown, NativeArt.Report
Chrome.IsFaded = NativeArt.IsFaded
local RefreshFocus = function() end
function Chrome.SetFocusRefresh(callback) RefreshFocus = callback end

-- Blizzard's panel pass re-places every open window as any one opens or closes:
-- relayout only on a changed key (shows, settles and refreshes always lay out).
function Chrome.FollowPanels(state, level)
    local key = state.captionKey
    if not key or not key.valid or not Policy.Placement(state, key, level, CaptionTitle(state.frame)) then
        return Chrome.ShowCaption(state, level)
    end
    Chrome.SyncMinimize(state)
    RefreshFocus(state.frame, NativeArt.FadeChanged(state))
end

local CELLS = { "closeCell", "toggleCell", "maximize", "minimize" }
function Chrome.HideCaption(state, keepMinimize)
    if state.captionKey then state.captionKey.valid = false end
    NS.CaptionTitles.Restore(state)
    for _, key in ipairs(CELLS) do
        if state[key] and (key ~= "minimize" or not keepMinimize) then state[key]:Hide() end
    end
    for target in pairs(state.nativeRoots or {}) do RestoreNative(state, target) end
    RefreshFocus(state.frame, NativeArt.FadeChanged(state))
end

local function PlaceCell(cell, anchor, width, height, level, kind)
    local w, h, actualLevel = cell:GetWidth(), cell:GetHeight(), cell:GetFrameLevel()
    if not Safety.Public(w) or not Safety.Public(h) or w ~= width or h ~= height then cell:SetSize(width, height) end
    if not Safety.Public(actualLevel) or actualLevel ~= level then cell:SetFrameLevel(level) end
    if anchor then Policy.Anchor(cell, "RIGHT", anchor, "LEFT", 0, 0) end
    LayoutCaption(cell, kind)
    if Safety.Read(cell, "IsShown") ~= true then cell:Show() end
    if kind == "minimize" then NS.WindowControlDelegate.Refresh(cell) end
    return cell
end

-- Blizzard_Calendar/Mainline/Blizzard_Calendar.xml (live 1b7e7107, forever
-- 2b3f0932): the filter occupies the space beside the native X. Both stay
-- native. Anchor our pair to the filter without walking the 42 day buttons.
local function CalendarCaption(state, level)
    local filter = Safety.Field(state.frame, "FilterButton")
    if NS.Client.IsGamepadUI() or not Safety.Read(state.close, "IsShown")
        or not Safety.Public(filter) or Safety.Read(filter, "GetParent") ~= state.frame then
        if state.fit then Chrome.LeaveFit(state) end
        return Chrome.HideCaption(state)
    end
    local middle = PlaceCell(state.maximize, filter, 22, 22, level, state.fit and "restore" or "maximize")
    if Policy.OffersMinimize(state) then
        PlaceCell(state.minimize, middle, 22, 22, level, "minimize")
    else
        state.minimize:Hide()
    end
    RefreshFocus(state.frame, NativeArt.FadeChanged(state))
end

local function SyncToggleDisabled(state, cell, repaint)
    local art = captionArt[cell]
    local disabled = art and NativeArt.ToggleDisabled(state.sizeToggle)
    if not art or art.disabled == disabled then return end
    art.disabled = disabled
    if disabled then art.hover, art.down = nil, nil end
    if state.captionKey then state.captionKey.toggleDisabled = disabled end
    if repaint then PaintCaption(cell) end
end

local function ToggleCell(state, anchor, width, height, level)
    local toggle = state.sizeToggle
    local maximize = Safety.Field(toggle, "MaximizeButton")
    if not Safety.Read(toggle, "IsShown") or not FadeNative(state, toggle) then
        if state.toggleCell then state.toggleCell:Hide() end
        return nil
    end
    local cell = DrawnCell(state, "toggleCell")
    Drive(maximize, cell)
    Drive(Safety.Field(toggle, "MinimizeButton"), cell)
    SyncToggleDisabled(state, cell)
    return PlaceCell(cell, anchor, width, height, level, Safety.Read(maximize, "IsShown") and "maximize" or "restore")
end

local function ShowStandaloneMinimize(state, level, besideClose)
    local button, frame = state.minimize, state.frame
    if state.name == "MSUFSuiteSpellLearningFrame" and frame.close then
        Policy.Anchor(button, "RIGHT", frame.close, "LEFT", -3, 0)
    elseif besideClose then
        PlaceMinimize(button, state, state.close)
    else
        Policy.PlaceExtraCaption(button, frame)
    end
    return PlaceCell(button, nil, 22, 22, level, "minimize")
end

local function PlaceCloseCell(state, width, height, level, ...)
    local close = DrawnCell(state, "closeCell")
    Policy.Anchor(close, "TOPRIGHT", state.frame, "TOPRIGHT", state.captionX, state.captionY)
    PlaceCell(close, nil, width, height, level, "close")
    Drive(state.close, close)
    FadeSockets(state, ...)
    return close
end

local function Layout(state, level, mayLeaveFit, ...)
    local width, height, room, inset, limit, right, scale = Chrome.CaptionSize(state, true, ...)
    local gamepad = NS.Client.IsGamepadUI()
    if mayLeaveFit and state.fit and (not width or gamepad) then
        Chrome.LeaveFit(state)
        return Layout(state, level, false, Safety.Call(state.frame, "GetChildren"))
    end
    local nativeClose = state.name == "CatalogShopFrame"
    local cells = width and not gamepad and not state.nativeCaption and (nativeClose or FadeNative(state, state.close))
    -- Combat leaves a shown caption where it is (a protected window can read
    -- as unsized there): Blizzard's buttons stay faded, the toggle's cell comes
    -- and goes with the toggle, and the window is laid out once combat ends.
    if not cells and NS.IsCombatLocked() and state.closeCell and state.closeCell:IsShown() then
        local toggle, shown = state.sizeToggle, Safety.Read(state.sizeToggle, "IsShown") == true
        if shown then FadeNative(state, toggle) end
        if state.toggleCell then
            state.toggleCell:SetShown(shown)
            if shown then SyncToggleDisabled(state, state.toggleCell, true) end
        end
        for target in pairs(state.nativeRoots or {}) do FadeNative(state, target) end
        return NS.CombatGate.RunOrDefer(state.replayKey, state.replayShow)
    end
    state.captionInset, state.captionLevel = nil, level
    local minimize = state.minimize and NS.WindowControlPolicy.OffersMinimize(state) and state.minimize
    if not minimize and state.minimize then state.minimize:Hide() end
    if not cells then
        state.captionPath = not width and "size" or gamepad and "gamepad" or "protected"
        local showMinimize = minimize and not gamepad and Safety.Read(state.close, "IsShown") ~= false
        Chrome.HideCaption(state, showMinimize)
        if not showMinimize then return end
        return ShowStandaloneMinimize(state, level, state.close and room == nil and not state.nativeCaption)
    end
    NS.CaptionTitles.Fit(state, limit, right, scale)
    state.captionInset, state.captionPath = inset, "cells"
    level = NativeArt.CaptionLevel(state, level)
    local toggle = state.sizeToggle and Safety.Read(state.sizeToggle, "IsShown")
    -- A tight title shrinks all cells alike before one of them gives way.
    local cells = ((state.maximize or toggle) and 1 or 0) + (minimize and 1 or 0)
    if cells > 0 and room < width * cells then width = math.max(18, math.floor(room / cells)) end
    local close = nativeClose and state.close or PlaceCloseCell(state, width, height, level, ...)
    local middle = state.sizeToggle and ToggleCell(state, close, width, height, level)
    local maximize = state.maximize
    if maximize and not middle and room >= width * 2 then
        middle = PlaceCell(maximize, close, width, height, level, state.fit and "restore" or "maximize")
    elseif maximize then
        -- Without its restore cell (Blizzard's size toggle took the place, or
        -- the title is too tight) a fitted window goes back to its own size.
        if state.fit then
            Chrome.LeaveFit(state)
            if not state.fit then return Chrome.ShowCaption(state, level) end
        end
        maximize:Hide()
    end
    if minimize and room >= width * (middle and 2 or 1) then
        PlaceCell(minimize, middle or close, width, height, level, "minimize")
    elseif minimize then
        ShowStandaloneMinimize(state, level, false)
    end
    -- After all fades: a changed faded set walks again, else focus checks topology.
    RefreshFocus(state.frame, NativeArt.FadeChanged(state))
    state.captionKey = state.captionKey or {}
    Policy.Placement(state, state.captionKey, state.captionLevel, CaptionTitle(state.frame))
end
function Chrome.ShowCaption(state, level)
    if state.captionKey then state.captionKey.valid = false end
    Chrome.SyncMinimize(state)
    if state.name == "CalendarFrame" and state.maximize then return CalendarCaption(state, level) end
    if not state.close or not Safety.Read(state.close, "IsShown") then return Layout(state, level, true) end
    return Layout(state, level, true, Safety.Call(state.frame, "GetChildren"))
end
local OPENING_SECONDS = 3
local opening, finalTimers = {}, {}
local watcher = CreateFrame("Frame")
watcher:Hide()

local function EndOpening(state)
    local timer = finalTimers[state]
    if timer then
        finalTimers[state] = nil
        timer:Cancel()
    end
    if opening[state] then
        opening[state] = nil
        if not next(opening) then
            watcher:SetScript("OnUpdate", nil)
            watcher:Hide()
        end
    end
    if not next(opening) and not next(finalTimers) then watcher:UnregisterEvent("PLAYER_REGEN_DISABLED") end
end
watcher:SetScript("OnEvent", function()
    for state in pairs(opening) do EndOpening(state) end
    for state in pairs(finalTimers) do EndOpening(state) end
end)

local function Watch(_, elapsed)
    for state, age in pairs(opening) do
        age = age + (elapsed or 0)
        opening[state] = age
        local cell = state.closeCell
        if age >= OPENING_SECONDS then
            EndOpening(state)
            if not NS.IsCombatLocked() then state.settle(OPENING_SECONDS .. "s") end
        elseif cell and cell:IsVisible() and NativeShown(state) then
            -- The combat event disarms every opening. Check the edge again
            -- before a repair, even when the native reset precedes that event.
            if NS.IsCombatLocked() then EndOpening(state) else state.settle(("%.2fs"):format(age)) end
        end
    end
end
local function WatchOpening(state)
    if not next(opening) then
        watcher:SetScript("OnUpdate", Watch)
        watcher:Show()
    end
    opening[state] = 0
end

function Chrome.Settle(state, level, allowed)
    -- The calendar borrows no native art and follows its anchor directly.
    if state.name == "CalendarFrame" and state.maximize then return end
    if Safety.Read(state.frame, "IsVisible") ~= true then return end
    state.settleLevel, state.settleAllowed = level, allowed
    state.settle = state.settle or function()
        if not state.settleAllowed(state) then return end
        Report(state)
        if finalTimers[state] and state.reported and not opening[state] then WatchOpening(state) end
        Chrome.ShowCaption(state, state.settleLevel)
    end
    if not state.watchHooked then
        state.watchHooked = true
        Safety.HookScript(state.frame, "OnHide", function()
            NS.Registry.CancelJob(state.settle)
            if opening[state] or finalTimers[state] then EndOpening(state) end
        end)
    end
    NS.Registry.QueueJob(state.settle)
    if NS.IsCombatLocked() then return end
    if not next(opening) and not next(finalTimers) then watcher:RegisterEvent("PLAYER_REGEN_DISABLED") end
    if not NativeArt.NeedsOpeningWatch(state) then
        local previous = finalTimers[state]
        if previous then previous:Cancel() end
        local timer
        timer = C_Timer.NewTimer(OPENING_SECONDS, function()
            if finalTimers[state] ~= timer then return end
            finalTimers[state] = nil
            EndOpening(state)
            if not NS.IsCombatLocked() and Safety.Read(state.frame, "IsVisible") == true then state.settle("3s") end
        end)
        finalTimers[state] = timer
        return
    end
    if finalTimers[state] then finalTimers[state]:Cancel() finalTimers[state] = nil end
    WatchOpening(state)
end

function Chrome.RecolorCaption(state)
    for _, key in ipairs(CELLS) do
        if state[key] then PaintCaption(state[key], true) end
    end
end

function Chrome.Fit(state)
    local fit, frame = state.fit, state.frame
    if fit.applying then return end
    local scale, current, x, y = fit.initialScale, fit.scale, fit.initialX, fit.initialY
    if scale then
        fit.initialScale, fit.initialX, fit.initialY = nil, nil, nil
    else
        scale, current, x, y = NS.WindowControlPolicy.FitGeometry(state)
        if not scale then return end
    end
    fit.applying = true
    if current ~= scale then NS.WindowControls.SetScale(frame, scale) end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    fit.applying = nil
end

local function ValidClose(candidate)
    if candidate and Safety.Read(candidate, "GetObjectType") == "Button"
        and not Safety.GetProtection(candidate) then
        return candidate
    end
end

function Chrome.FindClose(frame, name)
    if name == "CalendarFrame" then
        local close = Safety.Field(_G, "CalendarCloseButton")
        if Safety.Public(close) and Safety.Read(close, "GetParent") == frame then return ValidClose(close) end
    end
    return ValidClose(Safety.Field(frame, "ClosePanelButton"))
        or ValidClose(Safety.Field(Safety.Field(frame, "Border"), "CloseButton"))
        or ValidClose(Safety.Field(Safety.Field(frame, "BorderFrame"), "CloseButton"))
        or ValidClose(Safety.Field(_G, name .. "CloseButton"))
        or ValidClose(Safety.Field(frame, "CloseButton"))
end

local function NativeCaption(frame)
    return Safety.Field(frame, "MinimizeButton") or Safety.Field(frame, "MaximizeButton")
        or Safety.Field(frame, "MaximizeMinimize") or Safety.Field(frame, "MaximizeMinimizeFrame")
        or Safety.Field(frame, "MaximizeMinimizeButton") or Safety.Field(frame, "MaxMinButtonFrame")
end

function Chrome.HasNativeCaption(frame, name, close)
    local header = Safety.Read(close, "GetParent")
    return NativeCaption(frame) or (header ~= frame and NativeCaption(header))
        or Safety.Field(_G, name .. "MinimizeButton") or Safety.Field(_G, name .. "MaximizeButton")
end

function Chrome.LeaveFit(state)
    local Policy, fit, frame = NS.WindowControlPolicy, state.fit, state.frame
    if not fit or not Policy.CanChangeGeometry(frame) then return end
    state.fit = nil
    NS.WindowControls.SetScale(frame, fit.scale)
    if fit.laidOut and Policy.RestorePanel(state, fit.points[1][5]) then return end
    frame:ClearAllPoints()
    for _, point in ipairs(fit.points) do frame:SetPoint(unpack(point)) end
end

function Chrome.EndFit(state)
    local fit = state.fit
    if NS.WindowControlPolicy.CanChangeGeometry(state.frame) then
        Chrome.LeaveFit(state)
    else
        NS.CombatGate.RunOrDefer(fit, function()
            if state.fit == fit then
                Chrome.LeaveFit(state)
                if state.frame:IsShown() then NS.WindowControls.RefreshFrame(state.frame) end
            end
        end)
    end
end

function Chrome.ToggleFit(state, capturePoints)
    if state.fit then
        Chrome.LeaveFit(state)
    else
        local points = capturePoints(state.frame)
        if not points then return false end
        local scale, current, x, y = NS.WindowControlPolicy.FitGeometry(state)
        if not scale then return false end
        state.fit = { points = points, scale = current, initialScale = scale, initialX = x, initialY = y }
    end
    return true
end

PlaceMinimize = function(button, state, close)
    local anchor = close and Safety.Read(close, "GetPoint", 1)
    if type(anchor) == "string" and anchor:find("TOP", 1, true) then
        Policy.Anchor(button, "RIGHT", close, "LEFT", -3, 0)
    else
        Policy.Anchor(button, "TOPRIGHT", state.frame, "TOPRIGHT", -36, -4)
    end
end

-- Blizzard's own size toggle (a MaximizeMinimizeButton frame), or nil.
Chrome.PlaceMinimize = PlaceMinimize

function Chrome.NativeSizeToggle(frame, close)
    local header = Safety.Read(close, "GetParent")
    local toggle = NativeCaption(frame) or header ~= frame and NativeCaption(header) or nil
    if Safety.Public(toggle) and Safety.HasMethod(toggle, "HookScript")
        and Safety.Field(toggle, "MaximizeButton") and Safety.Field(toggle, "MinimizeButton") then
        return toggle
    end
end

-- Follow Blizzard's size buttons, and use our maximize cell on tabs
-- where Blizzard hides its toggle.
function Chrome.FollowSizeToggle(state, toggle)
    state.sizeToggle = toggle
    local function Relayout()
        local close = state.closeCell
        if close and Safety.Read(state.frame, "IsVisible") == true and Safety.Read(close, "IsVisible") == true
            and Safety.CanDecorate(close, not NS.IsCombatLocked()) then
            Chrome.ShowCaption(state, state.captionLevel)
        end
    end
    NS.WindowControlPolicy.ObserveCaptionToggle(state, toggle, Relayout)
    NativeArt.WatchToggleEnabled(toggle, function()
        local cell = state.toggleCell
        if cell and cell:IsShown() and Safety.Read(state.frame, "IsVisible") == true
            and Safety.CanDecorate(cell, not NS.IsCombatLocked()) then
            SyncToggleDisabled(state, cell, true)
        end
    end)
end
