local _, P = ...
-- The Skinning preview's Micro Bar, Battle.net toast and Blizzard damage meter
-- samples (pattern v2: every active element is in the preview, its sizes are
-- grips). Each is the preview's stage while its part is selected (preview.stage:
-- micro, toast, meter), and only while it is on, drawn from the current
-- settings with the skin's own painters on preview-owned frames: the Micro Bar
-- as MSUF_Suite_Skin/Adapters/OwnedMicroBarLayout.lua sizes it (Surface roles,
-- MicroMenuVisual icons, the buttons the game shows now), the toast as
-- MSUF_Suite_QualityOfLife/BattleNetToast.lua PaintPreview draws its Edit Mode
-- sample, the meter as MSUF_Suite_Skin/Adapters/DamageMeter.lua skins it (its
-- window, its rows' plates, its details window; a part that is off shows the
-- plain Blizzard look). Building or painting them never touches a game frame:
-- the real Micro Bar, toast and meter are skinned by the engine, not here.
-- Their screen positions stay in Edit Mode. Build a stage on first selection.
-- AppearancePreview.lua calls Shown(preview, skin), Layout(preview, top, width, microHeight) -> bottom and
-- Paint(preview, skin) on repaints.
local Tr = P.Tr
local K = P.PreviewCanvas
local Samples = {}
P.SkinningPreviewSamples = Samples
local TOAST = "bnetToast"
local CELL_WIDTH, CELL_HEIGHT = 32, 40 -- MainMenuBarMicroButton's size, whatever size its art has
local BAR_ROLES = { forever = "microBarForever", modern = "microBarModern", midnightDark = "microBarDark" }
local TOAST_WIDTH, TOAST_HEIGHT = 250, 63
local NOTE_HEIGHT = 20
-- BattleNetToast.lua PREVIEW_LINES: an online toast's three lines in their colors.
local TOAST_LINES = { { y = -10, r = .510, g = .773, b = 1 }, { y = -24, r = .510, g = .773, b = 1 },
    { y = -38, r = .486, g = .518, b = .541 } }
local OUTLINES = { "", "OUTLINE", "THICKOUTLINE" }

local function Clamp(value, low, high, fallback)
    value = tonumber(value) or fallback
    return math.max(low, math.min(high, value))
end

-- A surface spec changes only when a value changed: attach again only then.
local function Attach(skin, frame, spec, role, shape, radius, border, fill)
    if spec.role == role and spec.shape == shape and spec.radius == radius and spec.border == border
        and spec.fillVisible == fill then return end
    spec.role, spec.shape, spec.radius, spec.border, spec.fillVisible = role, shape, radius, border, fill
    spec.ownedArt = true
    skin.Surface.Attach(frame, spec)
end

------------------------------------------------------------------ Micro Bar
local function BuildMicro(preview, skin)
    local bar = K.Button(preview.canvas, 0, 0, 1, 1)
    local micro = { bar = bar, spec = {}, buttons = {}, shown = {} }
    preview.AddHandle(bar, "microBar")
    micro.root = CreateFrame("Frame", nil, bar)
    micro.portrait = { skin.OwnedMicroBarLayout.CreatePortrait(bar) }
    SetPortraitTexture(micro.portrait[1], "player")
    for index, name in ipairs(skin.MicroMenuSkin.BUTTON_NAMES) do
        local button = K.Button(micro.root, 0, 0, 28, 28)
        button:SetFrameLevel(bar:GetFrameLevel() + 2)
        preview.AddHandle(button, "microButton")
        local glyph = K.Button(button, 0, 0, 18, 18)
        glyph:ClearAllPoints()
        glyph:SetPoint("CENTER", button, "CENTER")
        glyph:SetFrameLevel(button:GetFrameLevel() + 2)
        preview.AddHandle(glyph, "microIcon")
        local icon = glyph:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(glyph)
        micro.buttons[index] = { frame = button, glyph = glyph, icon = icon, name = name, spec = {} }
    end
    preview.micro = micro
end

local function MicroShown(skin)
    local db = skin.DB
    return db.enabled ~= false and (db.blizzardWindowsEnabled ~= false or db.icons.microMenu.keepWithBlizzardWindows == true)
        and db.skins ~= nil and db.skins.microMenu == true
end

-- The buttons the game's menu shows now; all of them without that menu.
local function ShownButtons(micro, skin)
    local ReadField, Read, Public = skin.Safety.Field, skin.Safety.Read, skin.Safety.Public
    local menu, count = ReadField(_G, "MicroMenu"), 0
    if not Public(menu) then menu = nil end
    for _, button in ipairs(micro.buttons) do
        local native = menu and ReadField(_G, button.name)
        local visible = not menu
            or Public(native) and native ~= nil and Read(native, "GetParent") == menu and Read(native, "IsShown") == true
        button.frame:SetShown(visible)
        if visible then
            count = count + 1
            micro.shown[count] = button
        end
    end
    local total = menu and ReadField(menu, "numButtons")
    return count, Public(total) and total or count
end

-- The live bar's grid (each button's art is centered in its native hit box)
-- and OwnedMicroBarLayout.lua's shell around it. Fit and placement share this pass.
local function LayoutMicro(micro, skin)
    local settings, layout = skin.DB.icons.microMenu, skin.OwnedMicroBarLayout
    local count, buttonCount = ShownButtons(micro, skin)
    local horizontal = settings.orientation ~= "vertical"
    local perLine = math.max(1, math.min(layout.PerLine(settings), count))
    local lines = math.ceil(count / perLine)
    local size = math.floor(Clamp(settings.buttonSize, 20, 32, 28) + 0.5)
    local spacing = math.floor(Clamp(settings.spacing, -8, 16, -2) + 0.5)
    local columns, rows = horizontal and perLine or lines, horizontal and lines or perLine
    local growth = settings.growth
    for index = 1, count do
        local button = micro.shown[index]
        micro.shown[index] = nil
        local line, slot = math.floor((index - 1) / perLine), (index - 1) % perLine
        local column, row = horizontal and slot or line, horizontal and line or slot
        if growth == "LEFT_DOWN" or growth == "LEFT_UP" then column = columns - 1 - column end
        if growth == "LEFT_UP" or growth == "RIGHT_UP" then row = rows - 1 - row end
        button.frame:ClearAllPoints()
        button.frame:SetPoint("CENTER", micro.root, "TOPLEFT", column * (CELL_WIDTH + spacing) + CELL_WIDTH / 2,
            -row * (CELL_HEIGHT + spacing) - CELL_HEIGHT / 2)
        button.frame:SetSize(size, size)
    end
    local gridWidth = math.max(1, columns * CELL_WIDTH + (columns - 1) * spacing)
    local gridHeight = math.max(1, rows * CELL_HEIGHT + (rows - 1) * spacing)
    local width, height, scale, portraitSpace = layout.Shell(settings, gridWidth, gridHeight, buttonCount)
    micro.portraitShown = portraitSpace > 0
    micro.root:SetSize(gridWidth, gridHeight)
    micro.root:SetScale(scale)
    micro.root:ClearAllPoints()
    micro.root:SetPoint("CENTER", micro.bar, "CENTER", portraitSpace / 2, 0)
    micro.bar:SetSize(width, height)
    return width, height
end

local function GeometryOf(skin, settings)
    if settings.shape == "global" then return skin.DB.geometry.controlShape, skin.DB.geometry.radius end
    return settings.shape, settings.radius
end

local function PaintMicro(micro, skin)
    local settings = skin.DB.icons.microMenu
    local shape, radius = GeometryOf(skin, settings)
    local framed = settings.barFrame ~= false
    Attach(skin, micro.bar, micro.spec, BAR_ROLES[settings.barMaterial] or "microBar", shape, radius,
        framed and settings.barBorder or 0, framed and settings.barBackground == true)
    skin.OwnedMicroBarLayout.PaintPortrait(settings, micro.portraitShown, unpack(micro.portrait))
    local style = settings.iconStyle == "blizzard" and "blizzardIcons" or settings.iconStyle
    local size = math.floor(Clamp(settings.buttonSize, 20, 32, 28) + 0.5)
    local iconSize = math.floor(Clamp(settings.iconSize, 10, size - 4, 18) + 0.5)
    local r, g, b, a = 1, 1, 1, 1
    if skin.MicroMenuSkin and skin.MicroMenuSkin.GetIconColor then r, g, b, a = skin.MicroMenuSkin.GetIconColor("normal") end
    for _, button in ipairs(micro.buttons) do
        Attach(skin, button.frame, button.spec, "microButton", shape, radius, settings.buttonBorder,
            settings.buttonBackground == true)
        local visual = skin.MicroMenuVisual
        if visual then
            visual.PaintPreviewPlate(button, settings, size)
            visual.ApplyIcon(button.icon, button.name, style)
        end
        if skin.MicroMenuStates then button.icon:SetDesaturated(skin.MicroMenuStates.Desaturation(settings, false)) end
        button.icon:SetVertexColor(tonumber(r) or 1, tonumber(g) or 1, tonumber(b) or 1, tonumber(a) or 1)
        button.glyph:SetSize(iconSize, iconSize)
    end
end

------------------------------------------------------------------ Battle.net toast
local function Edges(frame)
    local edges = {}
    for index = 1, 4 do edges[index] = frame:CreateTexture(nil, "BORDER", nil, -8) end
    edges[1]:SetPoint("TOPLEFT") edges[1]:SetPoint("TOPRIGHT") edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT") edges[2]:SetPoint("BOTTOMRIGHT") edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT") edges[3]:SetPoint("BOTTOMLEFT") edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT") edges[4]:SetPoint("BOTTOMRIGHT") edges[4]:SetWidth(1)
    return edges
end

local function BuildToast(preview)
    local frame = CreateFrame("Button", nil, preview.canvas, "BackdropTemplate")
    frame:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
    preview.AddHandle(frame, "toast")
    local toast = { frame = frame, lines = {}, edges = Edges(frame) }
    toast.fill = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    toast.fill:SetAllPoints(frame)
    toast.stripe = frame:CreateTexture(nil, "BORDER", nil, -7)
    toast.stripe:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    toast.stripe:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    toast.stripe:SetWidth(2)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(40, 40)
    icon:SetPoint("LEFT", frame, "LEFT", 4, 0)
    icon:SetTexture("Interface\\FriendsFrame\\UI-Toast-ToastIcons")
    icon:SetTexCoord(0, .25, .5, 1)
    local text = K.Button(frame, 44, -6, TOAST_WIDTH - 64, 46)
    text:SetFrameLevel(frame:GetFrameLevel() + 2)
    preview.AddHandle(text, "toastText")
    local texts = { "Battle.net friend", UnitName("player") or "", _G.BN_TOAST_ONLINE }
    for index, spec in ipairs(TOAST_LINES) do
        local line = text:CreateFontString(nil, "OVERLAY")
        line:SetPoint("TOPLEFT", frame, "TOPLEFT", 44, spec.y)
        line:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        line:SetFontObject(_G.FriendsFont_Normal)
        P.SetTranslatedText(line, index == 1 and Tr(texts[index]) or texts[index])
        toast.lines[index] = line
    end
    preview.toast = toast
end

local function ToastShown()
    return P.SkinningStore.ToastHere() and P.Get(TOAST, "enabled") == true
end

local function Color(region, hex, alpha)
    local r, g, b = P.Suite.RGB(hex)
    region:SetColorTexture(r, g, b, alpha or 1)
end

local function PaintToastText(toast, config)
    for index, line in ipairs(toast.lines) do
        if config.suiteFont then
            local font = P.Suite.ResolveFont(config.font) or P.Suite.GlobalFontPath()
            P.S.SetFont(line, font, config.fontSize, P.S.FontFlags(OUTLINES[config.fontOutline] or "OUTLINE", config.fontRendering))
            local shadow = config.fontShadow == true
            line:SetShadowColor(0, 0, 0, shadow and (tonumber(config.fontShadowOpacity) or 0) / 100 or 0)
            local distance = shadow and tonumber(config.fontShadowDistance) or 0
            line:SetShadowOffset(distance, -distance)
        else
            line:SetFontObject(_G.FriendsFont_Normal)
        end
        local spec = TOAST_LINES[index]
        line:SetTextColor(spec.r, spec.g, spec.b)
    end
end

local function PaintToast(toast, preview)
    local config = P.PreviewConfig(TOAST, toast.frame, preview.Paint)
    if not config then return end
    local looks = P.Suite.QoLVisualStyles
    local palette = (tonumber(config.look) or 1) > 1 and looks and (looks[config.look - 1] or looks[1])
    toast.fill:SetShown(palette ~= nil and palette ~= false)
    toast.stripe:SetShown(palette and config.accent == true or false)
    for _, edge in ipairs(toast.edges) do edge:SetShown(palette ~= nil and palette ~= false) end
    if palette then
        Color(toast.fill, palette.background, (tonumber(config.opacity) or 100) / 100)
        for _, edge in ipairs(toast.edges) do Color(edge, palette.border, .95) end
        Color(toast.stripe, palette.accent, 1)
        if toast.frame.SetBackdrop then toast.frame:SetBackdrop(nil) end
    elseif toast.frame.SetBackdrop then
        toast.frame:SetBackdrop(_G.BACKDROP_TOAST_12_12)
    end
    toast.frame:SetScale(Clamp(config.scale, 50, 200, 100) / 100)
    PaintToastText(toast, config)
end

------------------------------------------------------------------ Blizzard damage meter
local METER_WIDTH, METER_ROW, METER_HEAD, METER_DETAILS_HEIGHT, METER_GAP = 250, 20, 24, 62, 8
-- A row's class-colored fill (Blizzard's own StatusBar) and its share of the longest bar.
local METER_ROWS = { { "Warrior", "5.2M", 1, .78, .61, .43 }, { "Mage", "3.8M", .73, .25, .78, .92 },
    { "Priest", "2.1M", .4, 1, 1, 1 } }

-- A skinned surface and the plain Blizzard stand-in at the same place: the sample shows one of them.
local function Pair(preview, parent, role, id)
    local skinned = preview.Box(parent, 0, 0, 1, 1, role)
    local plain = K.Button(parent, 0, 0, 1, 1)
    plain:SetFrameLevel(skinned:GetFrameLevel())
    local fill = plain:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints(plain)
    fill:SetColorTexture(.06, .06, .08, .85)
    preview.AddHandle(skinned, id)
    preview.AddHandle(plain, id)
    return { skinned = skinned, plain = plain }
end

local function PairPlace(pair, parent, x, y, width, height)
    for _, frame in ipairs({ pair.skinned, pair.plain }) do
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        frame:SetSize(width, height)
    end
end

local function PairShow(pair, skinned)
    pair.skinned:SetShown(skinned)
    pair.plain:SetShown(not skinned)
end

-- The same text on both looks.
local function PairLabel(preview, pair, text, x, y, right, token)
    preview.Label(pair.skinned, text, x, y, right, token)
    preview.Label(pair.plain, text, x, y, right, token)
end

local function BuildMeter(preview)
    local root = CreateFrame("Frame", nil, preview.canvas)
    local meter = { frame = root, rows = {} }
    meter.window = Pair(preview, root, "shell", "meterWindow")
    PairLabel(preview, meter.window, "Damage Meter", 10, -7, 10, "title")
    for index, spec in ipairs(METER_ROWS) do
        local row = Pair(preview, root, "card", "meterRows")
        row.fill = row.plain:CreateTexture(nil, "ARTWORK")
        row.fill:SetColorTexture(spec[4], spec[5], spec[6], .85)
        row.bar = row.skinned:CreateTexture(nil, "ARTWORK", nil, 2)
        row.bar:SetColorTexture(spec[4], spec[5], spec[6], .85)
        row.share = spec[3]
        PairLabel(preview, row, spec[1] .. "  " .. spec[2], 6, -4, 6)
        meter.rows[index] = row
    end
    meter.details = Pair(preview, root, "popup", "meterDetails")
    PairLabel(preview, meter.details, "Details", 8, -6, 8, "title")
    PairLabel(preview, meter.details, METER_ROWS[1][1] .. "  " .. METER_ROWS[1][2], 8, -24, 8)
    preview.meter = meter
end

local function MeterShown(skin)
    local db = skin.DB
    return db.enabled ~= false and db.blizzardWindowsEnabled ~= false and db.skins ~= nil and db.skins.damageMeter == true
end

local function LayoutMeter(preview, meter, top, width)
    local root, inner = meter.frame, math.min(width, METER_WIDTH)
    local rows = #meter.rows
    local windowHeight = METER_HEAD + rows * (METER_ROW + 2) + 6
    PairPlace(meter.window, root, 0, 0, inner, windowHeight)
    for index, row in ipairs(meter.rows) do
        local y = -(METER_HEAD + (index - 1) * (METER_ROW + 2))
        PairPlace(row, root, 6, y, inner - 12, METER_ROW)
        local fill = math.max(1, math.floor((inner - 14) * row.share))
        for _, texture in ipairs({ row.fill, row.bar }) do
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", texture:GetParent(), "TOPLEFT", 1, -1)
            texture:SetSize(fill, METER_ROW - 2)
        end
    end
    PairPlace(meter.details, root, 0, -(windowHeight + METER_GAP), inner, METER_DETAILS_HEIGHT)
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", preview.canvas, "TOPLEFT", 0, -top)
    root:SetSize(inner, windowHeight + METER_GAP + METER_DETAILS_HEIGHT)
end

-- The three parts the skin switches (Adapters/DamageMeter.lua): window, rows' plates, details window.
local function PaintMeter(meter, skin)
    local hud = skin.DB.hud
    PairShow(meter.window, hud.damageMeterWindows == true)
    PairShow(meter.details, hud.damageMeterDetails == true)
    for _, row in ipairs(meter.rows) do PairShow(row, hud.damageMeterRows == true) end
end

------------------------------------------------------------------ hooks
function Samples.Build(preview, skin)
    if preview.AddHandle == nil then return end
    local stage = preview.stage
    if stage == "micro" and not preview.micro and skin.Surface and skin.DB.icons and skin.DB.icons.microMenu then BuildMicro(preview, skin) end
    if stage == "toast" and not preview.toast and P.catalog[TOAST] then BuildToast(preview) end
    if stage == "meter" and not preview.meter then BuildMeter(preview) end
    if stage == "lossOfControl" and not preview.lossOfControl then
        local sample = skin.SemanticHUD.CreateAlertPreview(preview.canvas)
        preview.lossOfControl = sample
        preview.AddHandle(sample, stage)
        P.Suite.HostBridge.BindMoveToolbar(P.M, "suite_skin", sample, "Move in Edit Mode",
            skin.SemanticHUD.EnterAlertEditMode, skin.SemanticHUD.CanMoveAlert)
    end
end

-- The quest list, trainer list and selected addon's window use a sample-owned card.
local LIST_STAGES = { questList = true, spells = true, addonLook = true }
local QUESTS = { { "A Supply Run", 12, "3/6" }, { "Collect supplies", 13, "2/5" }, { "Defeat enemies", 14, "1/8" } }
local SPELLS = { { "Fireball", 2, 6 }, { "Frostbolt", 2, 8 }, { "Arcane Intellect", 2, 14 } }

local function BuildList(preview, stage)
    local frame = K.Button(preview.canvas, 0, 0, 320, 160)
    preview.AddHandle(frame, stage)
    local list = { frame = frame, labels = {}, details = {} }
    list.fill = frame:CreateTexture(nil, "BACKGROUND")
    list.fill:SetAllPoints(frame)
    list.edge = frame:CreateTexture(nil, "ARTWORK")
    list.edge:SetPoint("TOPLEFT", 10, -29)
    list.edge:SetPoint("TOPRIGHT", -10, -29)
    list.edge:SetHeight(1)
    list.title = preview.Label(frame, "", 10, -8, 10, "title")
    preview.labels[#preview.labels].addonFont = stage == "addonLook"
    for index = 1, 4 do
        list.labels[index] = preview.Label(frame, "", 12, -36, 12, "text")
        preview.labels[#preview.labels].addonFont = stage == "addonLook"
        list.details[index] = preview.Label(frame, "", 12, -36, 12, "muted")
        list.details[index]:SetJustifyH("RIGHT")
        preview.labels[#preview.labels].addonFont = stage == "addonLook"
    end
    frame:Hide()
    return list
end

local function ListRow(list, index, left, right, y, reserve)
    local label, detail = list.labels[index], list.details[index]
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", list.frame, "TOPLEFT", 12, y)
    label:SetPoint("TOPRIGHT", list.frame, "TOPRIGHT", -reserve, y)
    label:SetText(left)
    detail:ClearAllPoints()
    detail:SetPoint("TOPRIGHT", list.frame, "TOPRIGHT", -12, y)
    detail:SetText(right)
end

local function PaintList(preview, skin, stage)
    local list = preview[stage]
    local look = stage == "addonLook" and skin.AddonSkins.GetLook(preview.addonId)
    preview.nativeAddonFont = look and look.nativeFont == true
    local r, g, b, a = skin.Theme.GetColor("surface")
    list.fill:SetColorTexture(r, g, b, a * (look and look.softerWindow and .65 or 1))
    list.edge:SetColorTexture(skin.Theme.GetColor("accent"))
    P.SetTranslatedText(list.title, Tr(preview.subject))
    if stage == "addonLook" then
        ListRow(list, 1, Tr("Settings"), "", -44, 12)
        ListRow(list, 2, Tr("Window style"), Tr("Default"), -76, 80)
    elseif stage == "spells" then
        local learning = skin.DB.blizzardWindowsEnabled ~= false and skin.DB.skins.playerSpells ~= false and skin.DB.foreverSpellLearning ~= false
        for index, spell in ipairs(SPELLS) do
            list.labels[index]:SetShown(learning)
            list.details[index]:SetShown(learning)
            ListRow(list, index, Tr(spell[1]) .. "  " .. Tr("Rank %d"):format(spell[2]),
                Tr("Level %d"):format(spell[3]), -36 - (index - 1) * 25, 72)
        end
        ListRow(list, 4, skin.DB.foreverTrainerReminder and Tr("Visit your class trainer") or "", "", learning and -119 or -42, 12)
    else
        local compact = skin.WorldMapQuests.GetLayout() == "compact"
        for index, quest in ipairs(QUESTS) do
            local name, progress = Tr(quest[1]), quest[3]
            if compact then name = ("[%d]  %s"):format(quest[2], name) end
            ListRow(list, index, name, compact and progress or "", -36 - (index - 1) * (compact and 19 or 31), compact and 48 or 12)
        end
    end
end

-- Measuring the Micro Bar also gives its height for placement within this layout.
function Samples.NaturalWidth(preview)
    local stage = preview.stage
    if stage == "meter" then return METER_WIDTH end
    if stage == "lossOfControl" then return preview.lossOfControl:GetWidth() end
    if stage == "toast" then return TOAST_WIDTH * (P.Get(TOAST, "scale") or 100) / 100 end
    if LIST_STAGES[stage] then return 420 end
    if stage == "micro" and preview.micro then
        local skin = P.SkinningStore.Loaded()
        if skin and MicroShown(skin) then return LayoutMicro(preview.micro, skin) end
    end
end

-- Whether the stage's sample is on (its part's own switch).
function Samples.Shown(preview, skin)
    local stage = preview.stage
    if stage == "window" then return false end
    if stage == "lossOfControl" then return skin.SemanticHUD.AlertEnabled() end
    if stage == "addonLook" then return skin.DB.enabled ~= false and skin.AddonSkins.IsEnabled(preview.addonId) end
    if stage == "questList" then
        return skin.DB.enabled ~= false and skin.DB.blizzardWindowsEnabled ~= false and skin.DB.skins.worldMap ~= false
    end
    if stage == "spells" then
        return skin.DB.enabled ~= false and (skin.DB.foreverTrainerReminder == true
            or skin.DB.blizzardWindowsEnabled ~= false and skin.DB.skins.playerSpells ~= false and skin.DB.foreverSpellLearning ~= false)
    end
    if stage == "micro" then return preview.micro ~= nil and MicroShown(skin) end
    if stage == "toast" then return preview.toast ~= nil and ToastShown() end
    return preview.meter ~= nil and MeterShown(skin)
end

-- Places the stage's sample under `top` (px from the section top); returns the new bottom.
function Samples.Layout(preview, top, width, microHeight)
    local skin, micro, toast, meter = P.SkinningStore.Loaded(), preview.micro, preview.toast, preview.meter
    local shown = skin ~= nil and preview.stage ~= "window" and Samples.Shown(preview, skin)
    if micro then micro.bar:SetShown(shown and preview.stage == "micro") end
    if toast then toast.frame:SetShown(shown and preview.stage == "toast") end
    if meter then meter.frame:SetShown(shown and preview.stage == "meter") end
    if preview.lossOfControl then preview.lossOfControl:SetShown(shown and preview.stage == "lossOfControl") end
    for id in pairs(LIST_STAGES) do
        if preview[id] then preview[id].frame:SetShown(shown and preview.stage == id) end
    end
    if not shown then return top + NOTE_HEIGHT end
    if preview.stage == "lossOfControl" then
        local sample = preview.lossOfControl
        sample:ClearAllPoints()
        local padding = skin.DB.controlAlert.glow and 27 or 0
        sample:SetPoint("TOPLEFT", preview.canvas, "TOPLEFT", 0, -top - padding)
        return top + sample:GetHeight() + padding * 2
    end
    if LIST_STAGES[preview.stage] then
        local list = preview[preview.stage] or BuildList(preview, preview.stage)
        preview[preview.stage] = list
        local frame = list.frame
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", preview.canvas, "TOPLEFT", 0, -top)
        frame:SetSize(math.min(width, 420), 145)
        frame:Show()
        return top + frame:GetHeight()
    end
    if preview.stage == "micro" then
        local height = microHeight or select(2, LayoutMicro(micro, skin))
        micro.bar:ClearAllPoints()
        micro.bar:SetPoint("TOPLEFT", preview.canvas, "TOPLEFT", 0, -top)
        return top + height
    elseif preview.stage == "toast" then
        local scale = toast.frame:GetScale()
        toast.frame:ClearAllPoints()
        toast.frame:SetPoint("TOPLEFT", preview.canvas, "TOPLEFT", 0, -top / scale)
        return top + TOAST_HEIGHT * scale
    end
    LayoutMeter(preview, meter, top, width)
    return top + meter.frame:GetHeight()
end

-- What the samples' layout depends on: a change lays the stage out again.
local LAYOUT_KEYS = { "orientation", "growth", "buttonsPerLine", "buttonSize", "spacing", "padding", "scale", "layoutWidth",
    "barMaterial", "iconStyle" }
local function LayoutSignature(preview, skin)
    local parts = { preview.stage, tostring(Samples.Shown(preview, skin)), tostring(P.Get(TOAST, "scale")) }
    if preview.stage == "lossOfControl" then parts[#parts + 1] = tostring(skin.DB.controlAlert.glow) end
    local settings = skin.DB.icons and skin.DB.icons.microMenu or {}
    for _, key in ipairs(LAYOUT_KEYS) do parts[#parts + 1] = tostring(settings[key]) end
    return table.concat(parts, " ")
end

-- Repaints the stage's sample (after its layout, when it changed).
function Samples.Paint(preview, skin)
    local micro, toast, meter, stage = preview.micro, preview.toast, preview.meter, preview.stage
    if toast and stage == "toast" and ToastShown() then PaintToast(toast, preview) end
    local signature = LayoutSignature(preview, skin)
    if preview.samplesLaid ~= signature then
        preview.samplesLaid = signature
        preview.Layout()
    end
    if LIST_STAGES[stage] and preview[stage] and preview[stage].frame:IsVisible() then PaintList(preview, skin, stage) end
    if micro and stage == "micro" and MicroShown(skin) then PaintMicro(micro, skin) end
    if meter and stage == "meter" and MeterShown(skin) then PaintMeter(meter, skin) end
end
