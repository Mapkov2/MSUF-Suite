local _, P = ...
-- The wide overlay of an editor over the inspector (and, without a preview, the
-- parts list) for its big editors (registry editor "overlay:<id>": rule lists,
-- pattern editors, spell lists). The preview stays live beside it. Back and Done close it, and
-- so does Esc. Its content is built per overlay and part on first open and
-- reused; its rows are the real controls (EditorSettingRows) and the
-- module's own builders. A page built again (a new ui) gets a new frame over
-- its new inspector.
-- P.EditorOverlay.New(mod) returns mod.overlay (P.NameplatesOverlay); its
-- frame is mod.overlay.frame once built. Module hooks (mod.adapter, optional):
-- Overlays[id] = build(ui, holder, variant, y, width) -> bottom (an overlay
-- drawn by its own editor, one per variant), OverlayVariant(id, scope) (the
-- variant a scope uses, default the scope), OverlayRowSpec(key, spec).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EditorOverlay = {}
P.EditorOverlay = EditorOverlay
-- OVERLAY_LIFT: its frame level above the inspector's, so that the preview's frames never cover it.
local WIDTH, HEAD, PAD, PREVIEW_KEEP, OVERLAY_LIFT = 684, 44, 16, 160, 150
local Impl = {}

local function Kind(mod, ui)
    local nav = mod.nav
    return nav and (nav.Current()) or ui.scope
end

local function Variant(mod, overlay, scope)
    local hook = mod.adapter.OverlayVariant
    if hook then return hook(overlay, scope) end
    return scope or "all"
end

local function Special(mod, overlay)
    local specials = mod.adapter.Overlays
    return specials and specials[overlay]
end

------------------------------------------------------------------ content
local function RowSpec(mod, key)
    local record = mod.registry.Setting(key)
    local spec = { id = key, keys = { key }, record = record or {}, number = record and record.number or nil }
    local hook = mod.adapter.OverlayRowSpec
    if hook then hook(key, spec) end
    return spec
end

local function Shows(mod, key, suiteFont)
    local record = mod.registry.Setting(key)
    if not record or record.noControl or record.previewOnly or mod.registry.PreviewEdited(record) then return false end
    if record.font == "shared" then return not suiteFont end
    if record.font == "suite" then return suiteFont end
    return true
end

-- Lays out the content for one scope; returns its height.
local function Layout(mod, ui, content, kind)
    local suiteFont, y, shown = mod.rows.SuiteFont(), -8, {}
    content.kind = kind
    content.shown = {}
    local special = Special(mod, content.overlay)
    if not special then
        local opening = content.opening
        content.opening = nil
        for _, key in ipairs(mod.rows.OverlayKeys(content.part, content.overlay, kind)) do
            local row = content.rowByKey[key]
            local reused = opening and row
            if not row and Shows(mod, key, suiteFont) and not P.Combat() then
                local spec = RowSpec(mod, key)
                row = mod.rows.Build({ ctx = ui.ctx, ui = ui, part = content.part, parent = content.frame, scope = kind,
                    width = content.width, sectionId = content.sectionId }, spec)
                for _, owned in ipairs(spec.keys) do content.rowByKey[owned] = row end
            end
            if row and not shown[row] and Shows(mod, key, suiteFont) then
                shown[row] = true
                if reused then mod.rows.Refresh(row) end
                content.shown[#content.shown + 1] = row
            end
        end
    end
    for _, row in pairs(content.rowByKey) do if not shown[row] then row.frame:Hide() end end
    y = P.EditorSettingRows.PlaceGroup(content, content.frame, content.shown, content.width, y)
    if special then y = mod.overlay.Special(ui, content, kind, special, y) end
    content.height = -y + 12
    content.frame:SetHeight(content.height)
    return content.height
end

-- An overlay drawn by its own editor, one per variant (adapter.OverlayVariant).
function Impl.Special(mod, ui, content, kind, build, y)
    local variant = Variant(mod, content.overlay, kind)
    for key, frame in pairs(content.specials) do frame:SetShown(key == variant) end
    local frame = content.specials[variant]
    local fresh = content.opening or not frame
    content.opening = nil
    if not frame and not P.Combat() then
        frame = PixelLayoutRegion(CreateFrame("Frame", nil, content.frame))
        frame:SetPoint("TOPLEFT", content.frame, "TOPLEFT", 0, y)
        frame:SetSize(content.width + 32, 40)
        content.specials[variant] = frame
        local holder = { frame = frame, part = content.part, layout = content.layout }
        local refreshers, bottom = mod.rows.Capture(ui.ctx, build, ui, holder, variant, 0, content.width)
        content.specialRefreshers[variant] = refreshers
        frame:SetHeight(math.max(40, -(bottom or -40) + 8))
    end
    if not frame then return y end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", content.frame, "TOPLEFT", 0, y)
    frame:Show()
    content.special = frame
    -- Built or opened again: its controls show their state at once, not after the next page refresh.
    if fresh then
        for _, refresh in ipairs(content.specialRefreshers[variant]) do refresh() end
    end
    return y - frame:GetHeight()
end

local function Content(mod, ui, overlay, part)
    local frame = mod.overlay.frame
    local id = overlay .. ":" .. part.key
    local content = frame.contents[id]
    if content then return content end
    if P.Combat() then return nil end
    local body = PixelLayoutRegion(CreateFrame("Frame", nil, frame.content))
    body:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, 0)
    content = { overlay = overlay, part = part, frame = body, rowByKey = {}, specials = {}, specialRefreshers = {},
        width = frame:GetWidth() - 2 * PAD - 26, sectionId = mod.page .. "_overlay_" .. overlay }
    content.layout = function()
        if frame.current == content then mod.overlay.Layout(ui) end
    end
    frame.contents[id] = content
    return content
end

------------------------------------------------------------------ frame
local function SetTitle(mod, frame, content, kind, opening)
    local part, overlay = content.part, content.overlay
    local name = P.EditorRegistry.DisplayLabel(mod, part, kind)
    if not opening and name == frame.partName then return end
    frame.partName = name
    local labels, parts = mod.spec.scopeLabels, {}
    local label = type(labels) == "function" and labels(kind) or labels and labels[kind]
    if label then parts[#parts + 1] = Tr(label) end
    parts[#parts + 1] = name
    local first = mod.rows.OverlayKeys(part, overlay, kind)[1]
    parts[#parts + 1] = mod.rows.OverlayTitle(overlay, first and mod.registry.Setting(first))
    P.SetTranslatedText(frame.title, table.concat(parts, " \226\128\186 "))
end

local function HeadButton(mod, frame, label, width, point, x)
    local button = T.Button(frame, label, width, 24)
    button:SetPoint(point, frame, point, x, -10)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() mod.overlay.Close() end)
    return button
end

-- Over the inspector: from its right edge leftwards, as wide as the body allows. Beside a preview
-- (Parts | Preview | Inspector) it covers no more of the preview than leaves PREVIEW_KEEP of it
-- showing, and never the parts list.
local function Reach(ui)
    local columns = ui.columns
    if not (columns and columns.preview and columns.preview > 0) then return WIDTH end
    local parts, settings, preview = columns.listX, columns.inspectorX, columns.previewX
    if parts and parts > math.min(settings, preview) and parts < math.max(settings, preview) then return columns.inspector end
    if settings < preview then
        return columns.previewX + columns.preview - columns.inspectorX - PREVIEW_KEEP
    end
    return columns.inspector + columns.inspectorX - columns.previewX - PREVIEW_KEEP
end

local function Place(ui, frame)
    if ui.overlayColumn then
        frame:ClearAllPoints()
        frame:SetAllPoints(ui.overlayColumn)
        return
    end
    local inspector, parent = ui.inspector, frame:GetParent()
    local right = inspector:GetRight() or 0
    local left = parent:GetLeft() or right - WIDTH
    local forward = ui.columns and ui.columns.inspectorX < ui.columns.previewX
    local width = math.max(320, math.min(WIDTH, forward and WIDTH or right - left, Reach(ui)))
    frame:ClearAllPoints()
    local edge = forward and "LEFT" or "RIGHT"
    frame:SetPoint("TOP" .. edge, inspector, "TOP" .. edge, 0, 0)
    frame:SetPoint("BOTTOM" .. edge, inspector, "BOTTOM" .. edge, 0, 0)
    frame:SetWidth(width)
end

local function Dismiss(mod, ui, frame)
    if frame.current then frame.current.frame:Hide() end
    frame.current = nil
    if frame:IsShown() then frame:Hide() end
    if frame.restoreInspector then
        frame.restoreInspector = nil
        -- A shared overlay can outlive a tab switch to the look page.
        if ui.lookPage and ui.lookPage.active then return end
        ui.inspector:Show()
        -- Shown again it holds no part: paint it now, or its header buttons answer for none.
        if ui.inspector:IsVisible() then mod.inspector.Refresh(ui) end
    end
end

local function Build(mod, ui)
    local parent = ui.inspector:GetParent()
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    P.BasicsPanel.Surface(frame)
    frame:SetFrameLevel(ui.inspector:GetFrameLevel() + OVERLAY_LIFT)
    frame:EnableMouse(true)
    frame.back = HeadButton(mod, frame, "Back", 72, "TOPLEFT", PAD)
    frame.done = HeadButton(mod, frame, "Done", 72, "TOPRIGHT", -PAD)
    frame.done:Hide()
    frame.title = T.Font(frame, "GameFontNormal", "", T.colors.text, "card")
    frame.title:SetPoint("LEFT", frame.back, "RIGHT", 12, 0)
    frame.title:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)
    P.BasicsPanel.Attach(frame, "")
    frame.clip:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -HEAD)
    frame.clip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 8)
    frame.contents = {}
    frame:EnableKeyboard(true)
    frame:SetScript("OnKeyDown", function(self, key)
        local escape = key == "ESCAPE"
        if not P.Combat() then self:SetPropagateKeyboardInput(not escape) end
        if escape then mod.overlay.Close() end
    end)
    frame:SetScript("OnHide", function() Dismiss(mod, ui, frame) end)
    parent:HookScript("OnSizeChanged", function()
        if frame:IsVisible() and frame.current then
            Place(ui, frame)
            mod.overlay.Layout(ui)
        end
    end)
    M.TrackRefresh(ui.ctx, function() mod.overlay.Refresh() end)
    frame:Hide()
    mod.overlay.frame, mod.overlay.ui = frame, ui
    return frame
end

function Impl.Layout(mod, ui)
    local frame = mod.overlay.frame
    local content = frame and frame.current
    if not content then return end
    local scale = math.min(1, frame:GetWidth() / (content.width + 2 * PAD + 26))
    if content.scale ~= scale then
        content.scale = scale
        content.frame:SetScale(scale)
    end
    frame.contentHeight = Layout(mod, ui, content, content.kind or Kind(mod, ui)) * scale
    P.BasicsPanel.Scroll(frame, frame.offset or 0, true)
end

-- Opens an overlay of a part (kind: the inspected scope by default).
function Impl.Open(mod, ui, overlay, part, kind)
    part = mod.registry.Part(part)
    if not (ui and ui.inspector and part) then return nil end
    -- Built over the inspector of the ui it opens on: a rebuilt page drops the old frame.
    local frame = mod.overlay.frame
    if frame and mod.overlay.ui ~= ui then
        frame:Hide()
        frame = nil
    end
    frame = frame or Build(mod, ui)
    Place(ui, frame)
    local content = Content(mod, ui, overlay, part)
    if not content then return nil end
    kind = kind or Kind(mod, ui)
    if frame.current ~= content then
        if frame.current then frame.current.frame:Hide() end
        frame.current, frame.offset = content, 0
    end
    if ui.inspector:IsShown() then
        frame.restoreInspector = true
        ui.inspector:Hide()
    end
    SetTitle(mod, frame, content, kind, true)
    content.frame:Show()
    frame:Show()
    content.opening = true
    content.kind, frame.offset = kind, 0
    mod.overlay.Layout(ui)
    P.BasicsPanel.Scroll(frame, 0)
    P.BasicsPanel.Opened(content.frame)
    return content
end

function Impl.Close(mod)
    local frame = mod.overlay.frame
    if frame and frame:IsShown() then Dismiss(mod, mod.overlay.ui, frame) end
end

function Impl.IsOpen(mod) return mod.overlay.frame ~= nil and mod.overlay.frame:IsShown() end
function Impl.Current(mod) return mod.overlay.frame and mod.overlay.frame.current end

-- The page moves to another scope: an overlay drawn for the old one would still write there. One drawn once for
-- every scope (OverlayVariant) stays open.
function Impl.LeaveScope(mod, scope)
    local content = mod.overlay.Current()
    if content and Variant(mod, content.overlay, content.kind) ~= Variant(mod, content.overlay, scope) then mod.overlay.Close() end
end

-- The open overlay's rows and editor after a write; nothing while closed.
function Impl.Refresh(mod)
    local frame = mod.overlay.frame
    local content = frame and frame:IsVisible() and frame.current
    if not content then return end
    if mod.adapter.CustomName then SetTitle(mod, frame, content, content.kind) end
    for _, row in ipairs(content.shown) do mod.rows.Refresh(row) end
    local variant = Variant(mod, content.overlay, content.kind)
    for _, refresh in ipairs(content.specialRefreshers[variant] or {}) do refresh() end
end

-- Opens the overlay that holds `key` and scrolls its row into view.
function Impl.Reveal(mod, ui, key, kind, opts)
    local record = mod.registry.Setting(key)
    local overlay = record and record.editor and record.editor:match("^overlay:(.+)$")
    local part = overlay and mod.registry.PartOf(key)
    local content = part and mod.overlay.Open(ui, overlay, part, kind)
    if not content then return nil end
    local frame = mod.overlay.frame
    local row = content.rowByKey[key]
    local target = row and row.frame:IsShown() and row or nil
    local top = target and target.top or (content.special and 8 or 0)
    local height = target and target.height or 40
    top, height = top * content.scale, height * content.scale
    local visible = frame.clip:GetHeight() or 0
    if top < (frame.offset or 0) or top + height > (frame.offset or 0) + visible then P.BasicsPanel.Scroll(frame, top - 8) end
    if target and not (opts and opts.quiet) then
        mod.rows.Flash(target)
        if not (opts and opts.focus == false) then mod.rows.Focus(target) end
    end
    return target or content.special, content
end

function EditorOverlay.New(mod)
    local overlay = P.EditorRegistry.Bind(Impl, mod)
    overlay.WIDTH = WIDTH
    mod.overlay = overlay
    return overlay
end
