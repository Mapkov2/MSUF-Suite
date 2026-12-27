local _, P = ...
-- The scrolling basics area of an inspector (the panel next to a preview,
-- NameplatesInspector.lua): one panel per list of settings, built on first
-- use and kept, so elements with the same basics share one. A panel's
-- controls show their values at once (as the Minimap and DataTexts views
-- do): the refreshers its build added to the page run right away and move
-- to the panel, and a page refresh runs only the shown panel's.
local M, T = P.M, P.T
-- Every region joins MSUF's pixel-perfect layout.
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Panel = {}
P.BasicsPanel = Panel
local PAD, WHEEL_STEP = 12, 40
local THUMB_WIDTH, THUMB_MIN, THUMB_LEVEL = 3, 24, 50

-- The top of an inspector: its chrome, the swatch in the selected part's
-- color, the title, the group line under it and the facts text below. `pad` is
-- the side margin, `factsTop` the distance from the top where the facts start.
function Panel.AttachHeading(holder, pad, factsTop)
    local chrome = M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(holder, "sidebar", T) end
    holder.swatch = holder:CreateTexture(nil, "ARTWORK")
    holder.swatch:SetSize(10, 10)
    holder.swatch:SetPoint("TOPLEFT", holder, "TOPLEFT", pad, -14)
    holder.title = T.Font(holder, "GameFontNormal", "", T.colors.text, "card")
    holder.title:SetPoint("TOPLEFT", holder, "TOPLEFT", pad + 16, -11)
    holder.title:SetJustifyH("LEFT")
    holder.title:SetWordWrap(false)
    holder.group = T.Font(holder, "GameFontDisableSmall", "", T.colors.muted)
    holder.group:SetPoint("TOPLEFT", holder.title, "BOTTOMLEFT", 0, -3)
    holder.facts = T.Font(holder, "GameFontHighlightSmall", "", T.colors.text)
    holder.facts:SetPoint("TOPLEFT", holder, "TOPLEFT", pad, -factsTop)
    holder.facts:SetJustifyH("LEFT")
    holder.facts:SetSpacing(3)
end

-- A thin fallback scroll thumb on the right edge of `clip` while its content is taller than the view
-- (previews, or older hosts without T.StyleScrollFrame). `owner` keeps the thumb; `offset` is how far
-- the content is scrolled down (px, 0 or more).
function Panel.Thumb(owner, clip, contentHeight, offset)
    if clip and clip.styledScroll then
        if owner.scrollThumb then owner.scrollThumb:Hide() end
        return
    end
    local visible = clip:GetHeight() or 0
    local overflow = visible > 0 and contentHeight > visible + 1
    local thumb = owner.scrollThumb
    if not thumb then
        if not overflow then return end
        local holder = CreateFrame("Frame", nil, owner)
        holder:SetAllPoints(clip)
        holder:SetFrameLevel(clip:GetFrameLevel() + THUMB_LEVEL)
        thumb = holder:CreateTexture(nil, "OVERLAY")
        local color = T.colors.muted
        thumb:SetColorTexture(color[1], color[2], color[3], 0.8)
        thumb:SetWidth(THUMB_WIDTH)
        owner.scrollThumb = thumb
    end
    thumb:SetShown(overflow)
    if not overflow then return end
    local size = math.max(THUMB_MIN, math.floor(visible * visible / contentHeight))
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", clip, "TOPRIGHT", -1,
        -math.floor((visible - size) * (offset or 0) / (contentHeight - visible)))
    thumb:SetHeight(size)
end

function Panel.Scroll(holder, offset, keepMotion)
    local clip = holder.clip
    local height = math.max(1, holder.contentHeight or 1)
    local width = clip:GetWidth() or 0
    if width < 1 then width = (holder:GetWidth() or 0) - 2 end
    if width < 1 then
        local parent = holder:GetParent()
        if parent then width = (parent:GetWidth() or 0) - 2 end
    end
    holder.content:SetSize(math.max(1, width), height)
    local limit = math.max(0, height - clip:GetHeight())
    P.Suite.HostBridge.SyncScrollRange(clip, limit)
    holder.offset = math.max(0, math.min(limit, offset))
    if not keepMotion or clip:GetVerticalScroll() ~= holder.offset then clip:SetVerticalScroll(holder.offset) end
end

-- Inspectors, overlays, local search and parts lists use the host's wheel easing and reduced-motion preference.
function Panel.AttachScroll(holder)
    local clip = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, holder))
    holder.clip = clip
    clip:SetClipsChildren(true)
    holder.content = PixelLayoutRegion(CreateFrame("Frame", nil, clip))
    holder.content:SetSize(1, 1)
    clip:SetScrollChild(holder.content)
    clip:SetScript("OnVerticalScroll", function(_, offset) holder.offset = offset end)
    clip:EnableMouseWheel(true)
    clip:SetScript("OnMouseWheel", function(_, delta) Panel.Scroll(holder, (holder.offset or 0) - delta * WHEEL_STEP) end)
    if T.StyleScrollFrame then
        local bar = T.StyleScrollFrame(clip, holder)
        if bar then
            clip.styledScroll = true
            bar:ClearAllPoints()
            bar:SetPoint("TOPRIGHT", clip, "TOPRIGHT", 0, -2)
            bar:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT", 0, 2)
            bar:SetWidth(8)
        end
    end
    clip:HookScript("OnSizeChanged", function() Panel.Scroll(holder, holder.offset or 0, true) end)
end

function Panel.Opened(frame)
    if frame and not P.Suite.HostBridge.MenuReducedMotion() then
        T.PlayAlpha(frame, 0.65, 1, T.motion and T.motion.standard, nil, "OUT")
    end
end

-- The regions List.Place put in `content` that show, by their top (px under the content's top).
local function Placed(content)
    local placed = {}
    for _, region in ipairs({ content:GetChildren() }) do
        if region.listY and region:IsShown() then placed[region] = region.listY end
    end
    return placed
end

-- A fold step (at: 0 closed, 1 open). What follows the group slides between its two places (span: closed, open, laid
-- out), the group's rows show once the fold's edge has passed them and the scroll height follows.
local function PaintFold(driver)
    local fold = driver.suiteFold
    if not fold.spans then return end
    for region, span in pairs(fold.spans) do
        -- A layout during the fold placed the list anew; it stands as laid out.
        if region.listY ~= span[3] then
            fold.spans = nil
            return driver:Stop()
        end
    end
    local holder, at = fold.holder, driver.channels[1].value
    for region, span in pairs(fold.spans) do
        region:SetPoint("TOPLEFT", holder.content, "TOPLEFT", 0, -(span[1] + (span[2] - span[1]) * at))
    end
    local edge = fold.top + fold.full * at + 0.01
    for region, y in pairs(fold.rows) do region:SetShown(y + region:GetHeight() <= edge) end
    holder.contentHeight = fold.closedHeight + (fold.openHeight - fold.closedHeight) * at
    Panel.Scroll(holder, holder.offset or 0, true)
    if not driver:GetScript("OnUpdate") then fold.spans = nil end
end

-- The group's rows (shown only while it is open) and what follows them, from the places before and after the layout.
local function FoldPlaces(fold, before, after, open)
    local group, other = open and after or before, open and before or after
    local rows, spans, full = {}, {}, 0
    for region, y in pairs(group) do
        if y >= fold.top and not other[region] then
            rows[region] = y
            full = math.max(full, y + region:GetHeight() - fold.top)
        end
    end
    for region, y in pairs(after) do
        if y >= fold.top and not rows[region] then
            local was = before[region]
            spans[region] = open and { was or y - full, y, y } or { y, was or y + full, y }
        end
    end
    fold.rows, fold.spans, fold.full = rows, full > 0 and spans or nil, full
    return fold.spans ~= nil
end

-- A group of a parts list opens or closes with Menu2's fold motion, as 8.0's editor list does: W.PlayLayoutMotion's
-- 150 ms accordion curve, which "Reduce menu motion" snaps. layout(holder) places the list once, for the end; the fold
-- moves only what List.Place put under the group's `header`. A click while a fold moves ends that one first.
function Panel.Fold(holder, header, open, layout)
    local W, fold = P.W, holder.foldMotion
    if fold and fold.spans then fold.driver:Stop() end
    if not (W.CreateLayoutMotion and W.PlayLayoutMotion) or P.Suite.HostBridge.MenuReducedMotion() then
        layout(holder)
        if open then Panel.Opened(holder.content) end
        return
    end
    local before, height, offset = Placed(holder.content), holder.contentHeight or 0, holder.offset or 0
    layout(holder)
    if not (header.listY and header:IsShown()) then return end
    if not fold then
        fold = { holder = holder, driver = W.CreateLayoutMotion(holder, PaintFold) }
        fold.driver.suiteFold, fold.driver.channels[1] = fold, { value = 0, velocity = 0, target = 0 }
        holder.foldMotion = fold
    end
    fold.top = header.listY + header:GetHeight()
    if not FoldPlaces(fold, before, Placed(holder.content), open) then return end
    local laid = holder.contentHeight or 0
    fold.closedHeight, fold.openHeight = open and height or laid, open and laid or height
    holder.offset = offset
    local at = fold.driver.channels[1]
    at.value, at.velocity, at.target = open and 0 or 1, 0, open and 1 or 0
    W.PlayLayoutMotion(fold.driver)
    PaintFold(fold.driver)
end

-- Adds holder.clip (the caller places it), holder.content and holder.empty
-- (shown for an empty signature) to the frame `holder`.
function Panel.Attach(holder, emptyText)
    Panel.AttachScroll(holder)
    holder.empty = T.Font(holder.content, "GameFontDisableSmall", "", T.colors.muted)
    P.SetTranslatedText(holder.empty, emptyText)
    holder.empty:SetPoint("TOPLEFT", holder.content, "TOPLEFT", PAD - 1, -4)
    holder.empty:SetPoint("TOPRIGHT", holder.content, "TOPRIGHT", -PAD, -4)
    holder.empty:SetJustifyH("LEFT")
    holder.panels = {}
end

-- The holder changed width: its panels are built at one width, the last width's stay for a switch back (a page whose
-- tabs set their own width), a third width drops them. Basics' controls are out of the search, so a copy per width is safe.
function Panel.Fit(holder, width)
    if holder.current then holder.current:Hide() end
    local back = holder.otherPanels and holder.otherWidth == width and holder.otherPanels
    holder.otherPanels, holder.otherWidth = holder.panels, holder.panelWidth
    holder.panels, holder.current, holder.panelWidth = back or {}, nil, width
end

-- The shown panel's control values, after a page refresh or when it returns.
function Panel.RefreshCurrent(holder)
    local panel = holder and holder.current
    if not panel or not panel.refreshers then return end
    for _, refresh in ipairs(panel.refreshers) do refresh() end
end

-- build(panel, width) adds the controls and returns the y below them.
-- The host's sidebar chrome intentionally uses alpha .56. Editor rails need a solid reading surface.
function P.BasicsPanel.Surface(frame)
    local chrome = P.M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(frame, "sidebar", P.T) end
    local surface = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    local color = P.T.colors.coreShadow or P.T.colors.panel or { 0.04, 0.06, 0.09 }
    surface:SetAllPoints(frame)
    surface:SetColorTexture(color[1], color[2], color[3], 1)
end

local function Build(holder, ctx, build)
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, holder.content))
    local width = math.max(120, (holder.clip:GetWidth() or 0) - 26)
    local refreshers = ctx.refreshers or ctx.entry and ctx.entry.refreshers
    local first = refreshers and #refreshers + 1
    local bottom = build(panel, width)
    local own = {}
    if refreshers then
        for index = #refreshers, first, -1 do table.insert(own, 1, table.remove(refreshers, index)) end
        if not holder.refreshTracked then
            holder.refreshTracked = true
            local refreshCurrent = function() Panel.RefreshCurrent(holder) end
            if M.AddRefresher then M.AddRefresher(ctx, refreshCurrent) else refreshers[#refreshers + 1] = refreshCurrent end
        end
    end
    panel.refreshers = own
    for _, refresh in ipairs(own) do refresh() end
    panel.height = math.ceil(-bottom + 8)
    panel:SetHeight(panel.height)
    return panel
end

-- Shows the panel for `signature` ("" shows the empty text), building it
-- outside combat when it does not exist yet.
function Panel.Show(holder, ctx, signature, build)
    local panel = signature ~= "" and holder.panels[signature] or nil
    local built
    if signature ~= "" and not panel and not P.Combat() then
        panel, built = Build(holder, ctx, build), true
        holder.panels[signature] = panel
    end
    local changed = holder.current ~= panel
    if changed then
        if holder.current then holder.current:Hide() end
        holder.current, holder.offset = panel, 0
        -- A cached panel missed the page refreshes while hidden.
        if panel and not built then Panel.RefreshCurrent(holder) end
        if panel then
            panel:Show()
            Panel.Opened(panel)
        end
    end
    if panel then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", holder.content, "TOPLEFT", 0, 0)
        panel:SetPoint("TOPRIGHT", holder.content, "TOPRIGHT", 0, 0)
        panel:Show()
    end
    holder.empty:SetShown(signature == "")
    holder.contentHeight = panel and panel.height or 0
    Panel.Scroll(holder, holder.offset or 0, not changed)
end
