local _, P = ...
-- The player's personal resource display is a Blizzard frame, not one of the four unit plate types.
-- Keep the plate selection for the return trip. Only this menu sample uses fabricated health and auras.
local Personal = {}
P.NameplatesPersonal = Personal
local Panel, Rows, Overlay = P.BasicsPanel, P.NameplatesSettingRows, P.NameplatesOverlay
local T, ID = P.T, "nameplates"
local BUFFS = { 135932, 136116, 135987, 135940, 136075, 135953, 132333, 135944, 136101, 135987, 135973, 135964 }
local DEBUFFS = { 136118, 136182, 136139, 136207, 135817, 132155, 136197, 136210, 135813, 132100, 136127, 136224 }
local FLAT = "Interface\\Buttons\\WHITE8X8"
local BAR_WIDTH, GAP, PAD = 200, 3, 16

local function Bar(parent, r, g, b)
    local bar = CreateFrame("Frame", nil, parent)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
    back:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 3)
    back:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 6, -7)
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("TOPLEFT")
    bar.fill:SetPoint("BOTTOMLEFT")
    bar.fill:SetVertexColor(r, g, b)
    return bar
end

local function PaintBar(bar, texture, height, percent)
    bar:SetSize(BAR_WIDTH, height)
    if texture then bar.fill:SetTexture(texture) else bar.fill:SetAtlas("UI-HUD-CoolDownManager-Bar") end
    bar.fill:SetWidth(BAR_WIDTH * percent)
end

local function Icons(page, row, art, count, size, offset)
    for i = 1, math.max(count, #row) do
        local icon = row[i]
        if i <= count then
            if not icon then
                icon = P.Suite.PrepareIconTexture(page.sample:CreateTexture(nil, "OVERLAY"), true)
                icon:SetTexture(art[i])
                row[i] = icon
            end
            icon:ClearAllPoints()
            icon:SetSize(size, size)
            icon:SetPoint("BOTTOMLEFT", page.health, "TOPLEFT", (i - 1) * (size + GAP), 5 + offset)
            icon:Show()
        else
            icon:Hide()
        end
    end
end

local function Draw(page)
    local c = P.PreviewConfig(ID, page.preview, Draw, page)
    local enabled = c.nameplatePersonalEnabled ~= false
    local style = enabled and c.nameplatePersonalStyle or 1
    local mode = enabled and c.nameplatePersonalAuras or 1
    local count = c.nameplatePersonalAuraCount or 6
    local size = c.nameplatePersonalAuraSize or 20
    local texture = style == 3 and FLAT or style == 2 and P.Suite.ResolveTexture(c.nameplatePersonalTexture)
    local buffs, debuffs = mode == 2 or mode == 4, mode == 3 or mode == 4
    local hp, power = style == 3 and 10 or 17, style == 3 and 5 or 12
    PaintBar(page.health, texture, hp, .82)
    PaintBar(page.power, texture, power, .58)
    Icons(page, page.buffs, BUFFS, buffs and count or 0, size, 0)
    Icons(page, page.debuffs, DEBUFFS, debuffs and count or 0, size, buffs and size + GAP or 0)
    local rows = (buffs and 1 or 0) + (debuffs and 1 or 0)
    local width = math.max(BAR_WIDTH, rows > 0 and count * (size + GAP) - GAP or 0)
    local height = hp + power + 4 + rows * (size + GAP)
    page.sample:SetSize(width, height)
    page.sample:SetScale(math.max(.1, math.min(2, (page.preview:GetWidth() - 40) / width, (page.preview:GetHeight() - 72) / height)))
end

local function BuildRows(ui, page)
    local part = P.NameplatesRegistry.PartOf("nameplatePersonalStyle")
    local scope = P.NameplatesWorkspace.Kind()
    local env = { ctx = ui.ctx, ui = ui, part = part, parent = page.controls, scope = scope,
        width = page.width - 44, sectionId = "suite_nameplates_overlay_personalDisplay" }
    for _, key in ipairs(Rows.OverlayKeys(part, "personalDisplay", scope)) do
        local record = P.NameplatesRegistry.Setting(key)
        local row = Rows.Build(env, { id = key, keys = { key }, record = record, number = record.number })
        page.rows[#page.rows + 1], page.rowByKey[key] = row, row
    end
    page.height = 12 - P.EditorSettingRows.PlaceGroup(page, page.controls, page.rows, env.width, -6)
    page.controls:SetSize(page.width, page.height)
end

local function Build(ui)
    local frame = CreateFrame("Frame", nil, ui.body)
    frame:SetAllPoints(ui.body)
    local panel = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    Panel.Surface(panel)
    Panel.AttachScroll(panel)
    local title = T.Font(panel, "GameFontNormal", "", T.colors.text, "card")
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetText("Personal resource display")
    local hint = T.Font(panel, "GameFontHighlightSmall", "", T.colors.muted)
    hint:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -39)
    hint:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -39)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(true)
    hint:SetText("Style your own health and power bars. Set their visibility in Blizzard Edit Mode.")
    local view = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    P.NameplatesEditor.StyleCanvas(view)
    local sample = CreateFrame("Frame", nil, view)
    sample:SetPoint("CENTER")
    local page = { frame = frame, panel = panel, preview = view, sample = sample, hint = hint, rows = {}, rowByKey = {},
        controls = CreateFrame("Frame", nil, panel.content), width = math.max(320, math.min(520, ui.body:GetWidth() * .48)),
        health = Bar(sample, .14, .82, .28), power = Bar(sample, .1, .52, 1), buffs = {}, debuffs = {} }
    page.controls:SetPoint("TOPLEFT")
    page.power:SetPoint("BOTTOMLEFT", sample, "BOTTOMLEFT")
    page.health:SetPoint("BOTTOMLEFT", page.power, "TOPLEFT", 0, 4)
    ui.personalPage = page
    BuildRows(ui, page)
    return page
end

function Personal.Layout(ui)
    local page = ui.personalPage
    local width = math.max(1, ui.body:GetWidth())
    local stacked = ui.stackPreview or width < 610
    local height = math.max(1, ui.body:GetHeight())
    local panel = page.panel
    local left = stacked and width or math.min(width * .53, page.width)
    local top = stacked and math.floor(height * .6) or height
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT")
    panel:SetSize(left, top)
    local header = 50 + math.ceil(page.hint:GetStringHeight() or 28)
    panel.clip:ClearAllPoints()
    panel.clip:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -header)
    panel.clip:SetSize(left, math.max(1, top - header - 6))
    page.preview:ClearAllPoints()
    page.preview:SetPoint("TOPLEFT", panel, stacked and "BOTTOMLEFT" or "TOPRIGHT", stacked and 0 or 10, stacked and -8 or 0)
    page.preview:SetSize(stacked and width or width - left - 10, stacked and math.max(1, height - top - 8) or height)
    local scale = math.min(1, left / page.width)
    page.controls:SetScale(scale)
    panel.contentHeight = page.height * scale
    Panel.Scroll(panel, panel.offset or 0, true)
    Draw(page)
end

function Personal.Paint(ui)
    if ui.painting then return end
    ui.painting, ui._painted, ui.pendingDockLayout = true, true, nil
    if ui.host then ui.host.queued, ui.host.reason = false, nil end
    local page = ui.personalPage
    for _, row in ipairs(page.rows) do Rows.Refresh(row) end
    Personal.Layout(ui)
    ui.painting = nil
end

function Personal.Enter(ui)
    if ui.personalPreviewEnabled then return ui:Paint() end
    ui:CancelDrag(true)
    ui:Select(nil)
    P.EditorShell.ResetLayoutMotion(ui)
    local page = ui.personalPage or Build(ui)
    ui.personalPreviewEnabled = true
    P.EditorTopBar.BindPair(ui)
    ui.shiftPreview = nil
    for _, key in ipairs({ "canvas", "inspector", "elementPanel", "previewToolbar", "tools", "selectedTools", "sizeBar" }) do
        if ui[key] then ui[key]:Hide() end
    end
    if ui.selection then P.M.PreviewSelectionBar.SetShown(ui.body, false) end
    P.NameplatesPreviewMotion.Refresh(ui)
    page.frame:Show()
    ui:Paint()
end

function Personal.Leave(ui)
    ui.personalPage.frame:Hide()
    ui.personalPreviewEnabled, ui._lastGeomWidth = nil, nil
    ui.canvas:Show()
    ui:Layout()
    ui:Paint()
end

-- Keep the Whole nameplate shortcut and old search links pointed at the same controls as the tab.
local OpenOverlay, RevealOverlay = Overlay.Open, Overlay.Reveal
function Overlay.Open(ui, overlay, part, kind)
    if overlay ~= "personalDisplay" then return OpenOverlay(ui, overlay, part, kind) end
    if not P.Combat() and P.NameplatesWorkspace.Open("personal") then return ui.personalPage end
end

function Overlay.Reveal(ui, key, kind, opts)
    local record = P.NameplatesRegistry.Setting(key)
    if not record or record.editor ~= "overlay:personalDisplay" then return RevealOverlay(ui, key, kind, opts) end
    local page = Overlay.Open(ui, "personalDisplay")
    local row = page and page.rowByKey[key]
    if not row then return end
    Panel.Scroll(page.panel, row.top * page.controls:GetScale() - 8)
    if not (opts and opts.quiet) then
        Rows.Flash(row)
        if not (opts and opts.focus == false) then Rows.Focus(row) end
    end
    return row, page
end
