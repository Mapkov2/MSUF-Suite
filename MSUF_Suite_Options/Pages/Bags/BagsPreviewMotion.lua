local _, P = ...
-- The Bags preview's live samples (pattern v2 item 9): the bag window moves
-- as it does in the game (P.BagsPreviewMeta.motion lists the timing and the
-- runtime source of each):
--   openReveal  the window fades in when the view, the sample or the mode changes
--   tabTravel   the view tabs' shared selection slides to the chosen view
--   resizeEase  the window eases to a new size (items per row, visible rows...)
--   hoverFade   a view tab's surface fades .7 -> 1 on hover and back
-- Engine AnimationGroups on the pane's one driver (Menu/PreviewMotion.lua:
-- they play only while the preview shows and out of combat) and one Lua mover
-- while the window eases. Animations Off, reduced motion and combat snap every
-- sample (MSUF_Suite_Bags/Motion.lua Mode). Nothing runs while idle; groups
-- are forgotten once they finished.
local Motion = {}
P.BagsPreviewMotion = Motion
local ID = "bags"
local EDGES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" },
    { "TOPRIGHT", "BOTTOMRIGHT" } }

-- The animation mode the samples play now, nil while they snap.
local function Mode()
    local c = P.S.Config(ID)
    local bridge = P.Suite.HostBridge
    local reduced = bridge.MenuReducedMotion()
    if reduced or P.Combat() or c.animationMode == P.Suite.BagsAnimation.OFF then return nil end
    return c.animationMode
end

local function Full(mode) return mode == P.Suite.BagsAnimation.FULL end

local function Accent()
    return P.S.RGB(P.S.Config(ID).accentColor)
end

------------------------------------------------------------------ open reveal
-- MSUF_Suite_Bags/Motion.lua:73-83: .12 s Simple, .18 s Full.
local function Reveal(view, replay)
    local c = P.S.Config(ID)
    local stamp = tostring(view.selected) .. ":" .. tostring(c.inventoryView) .. ":" .. tostring(c.animationMode)
    if not replay and view.revealStamp == stamp then return end
    local first = view.revealStamp == nil
    view.revealStamp = stamp
    local mode = Mode()
    if first and not replay or not mode then return end
    local group = view.revealGroup
    if not group then
        group = view.preview.content:CreateAnimationGroup()
        group.fade = group:CreateAnimation("Alpha")
        group.fade:SetFromAlpha(0)
        group.fade:SetToAlpha(1)
        group:SetScript("OnFinished", function() view.motion:Group("openReveal", nil) end)
        view.revealGroup = group
    end
    group.fade:SetDuration(Full(mode) and .18 or .12)
    view.motion:Group("openReveal", group)
end

function Motion.Replay(view)
    if not view.frame:IsVisible() or not Mode() then return end
    Reveal(view, true)
    view.motion:Refresh()
end

------------------------------------------------------------------ tab travel
-- MSUF_Suite_Bags/TabSelection.lua: one accent fill (.154) with 1 px edges
-- (.7) under the chosen view's tab; it slides there (.12 s Simple, .16 s Full,
-- OUT smoothing) when the view changes.
local function Place(record, button)
    record.frame:ClearAllPoints()
    record.frame:SetPoint("TOPLEFT", button, "TOPLEFT")
    record.frame:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT")
    record.at = button
end

local function Selection(view)
    local record = view.tabSelection
    if record then return record end
    local content = view.preview.content
    local frame = CreateFrame("Frame", nil, content)
    frame:EnableMouse(false)
    frame:SetFrameLevel(content:GetFrameLevel())
    record = { frame = frame, fill = frame:CreateTexture(nil, "BACKGROUND"), edges = {} }
    record.fill:SetAllPoints(frame)
    for index, sides in ipairs(EDGES) do
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetPoint(sides[1])
        edge:SetPoint(sides[2])
        if index < 3 then edge:SetHeight(1) else edge:SetWidth(1) end
        record.edges[index] = edge
    end
    record.group = frame:CreateAnimationGroup()
    record.move = record.group:CreateAnimation("Translation")
    record.move:SetSmoothing("OUT")
    -- Finished or stopped (hide, combat, a new view): the fill rests on its tab.
    local function Arrive()
        if record.arriving then return end
        record.arriving = true
        if record.target then Place(record, record.target) end
        view.motion:Group("tabTravel", nil)
        record.arriving = nil
    end
    record.group:SetScript("OnFinished", Arrive)
    record.group:SetScript("OnStop", Arrive)
    view.tabSelection = record
    return record
end

local function TabTravel(view)
    local preview = view.preview
    local index = P.S.Config(ID).inventoryView
    local target = preview.viewButtons and preview.viewButtons[index]
    if not (target and target:IsShown()) then
        if view.tabSelection then view.tabSelection.frame:Hide() end
        return
    end
    local record = Selection(view)
    local r, g, b = Accent()
    record.fill:SetColorTexture(r, g, b, .154)
    for _, edge in ipairs(record.edges) do edge:SetColorTexture(r, g, b, .7) end
    record.frame:Show()
    record.group:Stop()
    local from, mode = record.at, Mode()
    record.target = target
    if from == target or not (from and from:IsShown()) or not mode then
        Place(record, target)
        return
    end
    local dx, dy = (target:GetLeft() or 0) - (from:GetLeft() or 0), (target:GetTop() or 0) - (from:GetTop() or 0)
    Place(record, from)
    record.move:SetOffset(dx, dy)
    record.move:SetDuration(Full(mode) and .16 or .12)
    view.motion:Group("tabTravel", record.group)
end

------------------------------------------------------------------ resize ease
-- MSUF_Suite_Bags/WindowMotion.lua:31-77: the window eases to its new size,
-- cubic ease-out, .12 s Simple, .16 s Full. The sample's slots stand at their
-- new places at once; only the window body (the content frame the chrome
-- hangs on) moves. A new view or sample does not ease (the reveal plays).
local function ResizeEase(view)
    local content = view.preview.content
    local width, height = content:GetWidth(), content:GetHeight()
    local stamp = tostring(view.selected) .. ":" .. tostring(P.S.Config(ID).inventoryView)
    local from = view.easeSize
    local same = view.easeStamp == stamp and view.easeExample == view.showcase
    view.easeExample = view.showcase
    view.easeSize, view.easeStamp = { width, height }, stamp
    local mode = Mode()
    -- A new paint replaces an ease in progress (its size is the new start).
    view.motion:Untrack("resizeEase")
    if not (same and from and mode) or (from[1] == width and from[2] == height) then return end
    local duration, elapsed = Full(mode) and .16 or .12, 0
    content:SetSize(from[1], from[2])
    view.motion:Track("resizeEase", function(dt)
        elapsed = math.min(duration, elapsed + dt)
        local t = elapsed / duration
        local eased = 1 - (1 - t) * (1 - t) * (1 - t)
        content:SetSize(from[1] + (width - from[1]) * eased, from[2] + (height - from[2]) * eased)
        return elapsed < duration
    end)
end

------------------------------------------------------------------ hover fade
-- MSUF_Suite_Bags/Appearance.lua Button + Motion.lua Hover: a view tab has an
-- accent surface (.065) at .7 and a 1 px rule (.13); hovering fades the
-- surface to 1 in .12 s (from where it is), leaving fades it back.
local function Hover(view, button, entered)
    local surface, goal = button.surface, entered and 1 or .7
    local group = surface.hoverGroup
    local from = surface:GetAlpha()
    if group:IsPlaying() then
        local progress = group.fade.GetSmoothProgress and group.fade:GetSmoothProgress() or 0
        from = group.from + (group.goal - group.from) * progress
        group:Stop()
    end
    local key = "hoverFade" .. button.previewTab
    if not Mode() then
        view.motion:Group(key, nil)
        surface:SetAlpha(goal)
        return
    end
    group.from, group.goal = from, goal
    surface:SetAlpha(from)
    group.fade:SetFromAlpha(from)
    group.fade:SetToAlpha(goal)
    view.motion:Group(key, group)
    view.motion:Refresh()
end

local function Decorate(view)
    for index, button in ipairs(view.preview.viewButtons or {}) do
        local surface = button:CreateTexture(nil, "BACKGROUND")
        surface:SetAllPoints(button)
        surface:SetAlpha(.7)
        local rule = button:CreateTexture(nil, "BORDER")
        rule:SetPoint("BOTTOMLEFT")
        rule:SetPoint("BOTTOMRIGHT")
        rule:SetHeight(1)
        local group = surface:CreateAnimationGroup()
        group:SetToFinalAlpha(true)
        group.fade = group:CreateAnimation("Alpha")
        group.fade:SetDuration(.12)
        group.fade:SetSmoothing("OUT")
        group:SetScript("OnFinished", function() view.motion:Group("hoverFade" .. index, nil) end)
        surface.hoverGroup = group
        button.surface, button.rule, button.previewTab = surface, rule, index
        button:HookScript("OnEnter", function() Hover(view, button, true) end)
        button:HookScript("OnLeave", function() Hover(view, button, false) end)
    end
    view.tabsDecorated = true
end

local function PaintTabs(view)
    local r, g, b = Accent()
    for _, button in ipairs(view.preview.viewButtons or {}) do
        button.surface:SetColorTexture(r, g, b, .065)
        button.rule:SetColorTexture(r, g, b, .13)
    end
end

------------------------------------------------------------------ page
-- After every paint of the sample (BagsPreview.lua Paint -> view:Painted).
function Motion.Painted(view)
    if not view.preview or not view.motion then return end
    if not view.tabsDecorated then Decorate(view) end
    PaintTabs(view)
    Reveal(view)
    TabTravel(view)
    ResizeEase(view)
    view.motion:Refresh()
end
