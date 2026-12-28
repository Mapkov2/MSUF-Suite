local _, P = ...
-- The sample UI of STYLE > Shapes (Shapes.lua): a small scene in each family tile and the big one in the preview,
-- drawn with the painters the modules use (MapkoSkin.lua windows and controls, ShapeArt.lua bars, MSUF's icon
-- shapes). Built once; Paint touches only the pieces whose geometry, bar material or icon shape changed since their
-- last paint. Without the skin the windows and buttons stay square, as they do in the game then. In the preview an
-- orange dot marks each target that keeps its own shape.
local T = P.T
local Suite = P.Suite
local Skin, Art, Bridge, Shape = Suite.Skin, Suite.ShapeArt, Suite.HostBridge, Suite.Shape
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICONS = { 132355, 135932, 135920, 132164, 132337, 132223 }
local HEALTH, ENEMY, POWER, CAST, XP = { .18, .8, .35 }, { .85, .2, .2 }, { .2, .45, 1 }, { 1, .75, .2 }, { .6, .35, .95 }
local METER = { { .78, .61, .43 }, { .25, .78, .92 }, { .96, .55, .73 }, { .67, .83, .45 } }
local MAP = { .16, .22, .14 }
local Scene = {}
P.ShapesScene = Scene

-- One window, a bar with a switch, two buttons and three icons: each family tile draws it in its family.
Scene.MINI = { width = 200, height = 112,
    { "window", 0, 0, 200, 112, title = "Bags", close = true },
    { "bar", 12, 30, 128, 8, color = "accent", value = .7 },
    { "toggle", 154, 27, 32, 14 },
    { "button", 12, 46, 62, 18, text = "Accept" },
    { "button", 80, 46, 52, 18, text = "Pass" },
    { "icons", 12, 74, 28, 28, count = 3 },
}

-- The preview: every piece draws the shape of the target it stands for (MSUF's unit frame bars: their part's).
Scene.FULL = { width = 560, height = 540,
    { "bar", 0, 0, 200, 22, target = "frames", part = "unitFrames", color = HEALTH, value = .78, text = "Mapko" },
    { "bar", 0, 26, 200, 6, target = "frames", part = "powerBars", color = POWER, value = .66 },
    { "bar", 220, 0, 180, 22, target = "nameplates", color = ENEMY, value = .64, text = "Gnoll Mystic" },
    { "bar", 220, 26, 180, 10, target = "nameplates", color = CAST, value = .45, text = "Shadow Bolt" },
    { "panel", 420, 0, 130, 130, target = "minimap", fill = MAP, lines = { "21:47" } },
    { "window", 0, 56, 250, 180, target = "bags", title = "Backpack", close = true },
    { "icons", 12, 86, 34, 34, target = "bags", count = 4 },
    { "button", 12, 202, 70, 20, target = "controls", text = "Accept" },
    { "button", 90, 202, 60, 20, target = "controls", text = "Pass" },
    { "toggle", 200, 204, 34, 16, target = "controls" },
    { "panel", 270, 146, 200, 84, target = "tooltips", lines = { "Gnoll Mystic", "Level 80 Humanoid (Elite)" } },
    { "bar", 280, 204, 180, 6, target = "tooltips", color = ENEMY, value = .64 },
    { "icons", 0, 256, 38, 38, target = "cooldownManager", count = 6 },
    { "window", 270, 250, 280, 124, target = "damageMeter", title = "Damage Done" },
    { "bar", 280, 276, 260, 18, target = "damageMeter", color = METER[1], value = 1, text = "1. Mapko" },
    { "bar", 280, 298, 260, 18, target = "damageMeter", color = METER[2], value = .92, text = "2. Jainara" },
    { "bar", 280, 320, 260, 18, target = "damageMeter", color = METER[3], value = .83, text = "3. Sylvia" },
    { "bar", 280, 342, 260, 18, target = "damageMeter", color = METER[4], value = .72, text = "4. Thrynn" },
    { "panel", 0, 316, 250, 120, target = "chat",
        lines = { "[Thrynn]: tank for Ara-Kara +12", "[Guild] Sylvia: gz on the trinket!", "Mapko says: on my way" } },
    { "window", 270, 390, 280, 112, target = "windows", title = P.Tr("Settings"), close = true },
    { "button", 294, 416, 232, 32, target = "controls", text = P.Tr("Bags"), fill = "accent" },
    { "button", 294, 454, 232, 32, target = "controls", text = P.Tr("Action bars") },
    { "bar", 0, 522, 550, 10, target = "hud", color = XP, value = .64 },
}

local function Color(color)
    if color == "accent" then return T.colors.accent end
    return color
end

------------------------------------------------------------------ painting
-- A texture in a skin geometry (nil: square) and its colour; nothing when the geometry is the one it has.
local function Fill(texture, geometry, color, alpha)
    geometry = geometry or false
    if texture.geometry == geometry then return end
    texture.geometry = geometry
    Skin.ShapeOwnedTexture(texture, geometry or nil)
    if not geometry then texture:SetTexture(WHITE) end
    texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
end

local FILL_ALPHA = .96
local function PaintBox(box, geometry, fill, edge)
    Fill(box.edge, geometry, edge or T.colors.border)
    Fill(box.fill, geometry, fill or T.colors.panel, FILL_ALPHA)
end

local PAINT = {}
function PAINT.window(piece, family, size, lean, target, trial)
    local geometry
    if target == "windows" and not trial then
        geometry = Skin.GetOwnedWindowGeometry()
    elseif trial and not trial.shape and target == "bags" and Shape.RoundsAllWindows()
        or not trial and target and Shape.RoundedBySkin(target) then
        geometry = Skin.GetRoundedWindowGeometry()
    else
        geometry = Skin.GetWindowShape(family, size, lean)
    end
    PaintBox(piece, geometry, piece.color)
end
local function MapShape(piece, trial)
    local shape = P.Get("minimap", "shape")
    if trial then shape = trial.own and trial.value or Suite.MinimapShape.SQUARE end
    if piece.mapShape ~= shape then
        piece.mapShape = shape
        local width = piece:GetWidth()
        piece:SetHeight(shape == Suite.MinimapShape.WIDE and width * 2 / 3 or width)
        piece.circle = shape == Suite.MinimapShape.CIRCLE
        if piece.circle then
            local path = Suite.MinimapStyle.MapArt({ shape = shape })
            PaintBox(piece, nil, piece.color)
            piece.fill:SetTexture(path)
            piece.edge:SetTexture(path)
            piece.fill.geometry, piece.edge.geometry = 0, 0
        end
    end
    if piece.circle then return true end
    if shape == Suite.MinimapShape.WIDE then PaintBox(piece, nil, piece.color) return true end
end

function PAINT.panel(piece, family, size, lean, target, trial)
    if target == "minimap" and MapShape(piece, trial) then return end
    PAINT.window(piece, family, size, lean, target, trial)
end

-- Family tiles show their own step. The full scene also respects a manual Skin control shape.
local function Control(height, family, size, lean, target, trial)
    if trial then
        if trial.shape == "square" then return nil end
        return Skin.GetOwnedControlGeometry(height, family, lean, size)
    end
    if target and family == "square" and Shape.IsExplicit(target) then return nil end
    if target and Skin.WindowsEnabled() then return Skin.GetOwnedControlGeometry(height) end
    return Skin.GetOwnedControlGeometry(height, family, lean, size)
end

local WHITE_TEXT = { 1, 1, 1, 1 }
local function Linear(fill, edge)
    local c = fill * FILL_ALPHA + edge * (1 - FILL_ALPHA)
    if c <= .04045 then return c / 12.92 end
    return ((c + .055) / 1.055) ^ 2.4
end

-- The skin updates palette tables in place, independently of the shape.
local function ButtonLayer(texture, geometry, color, alpha)
    local r, g, b = color[1], color[2], color[3]
    local changed = texture.red ~= r or texture.green ~= g or texture.blue ~= b
    if texture.geometry ~= (geometry or false) then
        Fill(texture, geometry, color, alpha)
    elseif changed then
        texture:SetVertexColor(r, g, b, alpha)
    end
    if changed then texture.red, texture.green, texture.blue = r, g, b end
    return changed
end

function PAINT.button(piece, family, size, lean, target, trial)
    local geometry = Control(piece.size, family, size, lean, target, trial)
    if not piece.color then return PaintBox(piece, geometry, T.colors.header) end
    local fill, edge = Color(piece.color), T.colors.border
    local changed = ButtonLayer(piece.edge, geometry, edge, 1)
    if ButtonLayer(piece.fill, geometry, fill, FILL_ALPHA) or changed then
        -- Black and white have equal contrast at relative luminance sqrt(.05 * 1.05) - .05.
        local light = .2126 * Linear(fill[1], edge[1]) + .7152 * Linear(fill[2], edge[2]) + .0722 * Linear(fill[3], edge[3])
        local ink = light > .17913 and 0 or 1
        if piece.ink ~= ink then
            piece.ink = ink
            piece.label:SetTextColor(ink, ink, ink, 1)
        end
    end
end

function PAINT.toggle(piece, family, size, lean, target, trial)
    PaintBox(piece, Control(piece.size, family, size, lean, target, trial), T.colors.accent)
    PaintBox(piece.knob, Control(piece.size - 4, family, size, lean, target, trial), T.colors.title)
end

function PAINT.bar(piece, family, size, lean)
    local material = Art.BarMaterial(family, size, lean)
    if piece.material == material then return end
    piece.material = material
    Art.ShapeBar(piece, material, piece:GetStatusBarTexture(), piece.bg)
    local rim = Art.BarRim(piece)
    if rim then
        rim:SetVertexColor(0, 0, 0, .9)
        rim:SetShown(material ~= nil)
    end
end

function PAINT.icon(piece, family, size, lean)
    local shape = Art.IconShape(family, lean, size)
    if piece.shape == shape then return end
    piece.shape = shape
    Bridge.ApplyIconShape(piece, shape or "RECTANGLE", piece.art, nil, piece.art)
end

------------------------------------------------------------------ building
local function Place(frame, parent, x, y, w, h)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    frame:SetSize(w, h)
    return frame
end

local function Text(parent, text, template, point, x, y, color)
    local label = T.Font(parent, template or "GameFontHighlightSmall", text, color or T.colors.text)
    label:SetPoint(point or "TOPLEFT", parent, point or "TOPLEFT", x or 8, y or -6)
    return label
end

-- A box: its edge and, 1 px inside, its fill (a window, a panel, a button or a swatch).
local function Box(parent)
    local box = CreateFrame("Frame", nil, parent)
    box.edge = box:CreateTexture(nil, "BACKGROUND")
    box.edge:SetAllPoints()
    box.fill = box:CreateTexture(nil, "BORDER")
    box.fill:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    box.fill:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -1, 1)
    box.edge.geometry, box.fill.geometry = 0, 0
    return box
end

local function Add(scene, piece, kind, spec)
    piece.kind, piece.target, piece.part = kind, spec.target, spec.part
    scene.pieces[#scene.pieces + 1] = piece
    return piece
end

local BUILD = {}
function BUILD.window(scene, spec)
    local box = Add(scene, Place(Box(scene.frame), scene.frame, spec[2], spec[3], spec[4], spec[5]), spec[1], spec)
    box.color = spec.fill
    if spec.title then Text(box, spec.title, "GameFontNormalSmall", "TOPLEFT", 16, -6) end
    if spec.close then Text(box, "×", "GameFontHighlight", "TOPRIGHT", -16, -4) end
    for index, line in ipairs(spec.lines or {}) do Text(box, line, nil, "TOPLEFT", 8, -6 - (index - 1) * 16) end
end
BUILD.panel = BUILD.window

function BUILD.button(scene, spec)
    local box = Add(scene, Place(Box(scene.frame), scene.frame, spec[2], spec[3], spec[4], spec[5]), "button", spec)
    box.size, box.color = spec[5], spec.fill
    if spec.fill then
        box.ink = 1
        box.label = Text(box, spec.text, nil, "CENTER", 0, 0, WHITE_TEXT)
    else
        Text(box, spec.text, nil, "CENTER", 0, 0)
    end
end

function BUILD.toggle(scene, spec)
    local box = Add(scene, Place(Box(scene.frame), scene.frame, spec[2], spec[3], spec[4], spec[5]), "toggle", spec)
    box.size = spec[5]
    box.knob = Box(box)
    box.knob:SetSize(spec[5] - 4, spec[5] - 4)
    box.knob:SetPoint("RIGHT", box, "RIGHT", -2, 0)
end

function BUILD.bar(scene, spec)
    local bar = Place(CreateFrame("StatusBar", nil, scene.frame), scene.frame, spec[2], spec[3], spec[4], spec[5])
    local color = Color(spec.color)
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(color[1], color[2], color[3], 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(spec.value)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, .55)
    if spec.text then Text(bar, spec.text, nil, "LEFT", 6, 0) end
    Add(scene, bar, "bar", spec)
end

function BUILD.icons(scene, spec)
    local size = spec[4]
    for index = 1, spec.count do
        local icon = Place(CreateFrame("Frame", nil, scene.frame), scene.frame, spec[2] + (index - 1) * (size + 6), spec[3], size, size)
        icon.art = P.Suite.PrepareIconTexture(icon:CreateTexture(nil, "ARTWORK"), true)
        icon.art:SetAllPoints()
        icon.art:SetTexture(ICONS[index])
        Add(scene, icon, "icon", spec)
    end
end

-- The scene of `layout` (MINI or FULL) centred in `parent`; Fit scales it, Paint draws its shapes. Each target's
-- dot sits on the top right corner of its first piece (an icon row's last icon).
function Scene.New(parent, layout)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(layout.width, layout.height)
    frame:SetPoint("CENTER", parent, "CENTER")
    local scene = { frame = frame, layout = layout, pieces = {}, dots = {}, drawn = {} }
    for _, spec in ipairs(layout) do
        BUILD[spec[1]](scene, spec)
        local id = spec.target
        if id and not scene.dots[id] then
            local piece = scene.pieces[#scene.pieces]
            local dot = P.ShapeOwnDot(piece, 8)
            dot:SetPoint("CENTER", piece, "TOPRIGHT")
            dot:Hide()
            scene.dots[id] = dot
        end
    end
    return scene
end

function Scene.Fit(scene, width, height)
    local layout = scene.layout
    local scale = math.min((width or 0) / layout.width, (height or 0) / layout.height)
    if scale > 0 and scene.scale ~= scale then
        scene.scale = scale
        scene.frame:SetScale(scale)
    end
end

-- The page's entry of each target (Shape.Targets: MSUF's row too on a host that hands out frame shapes).
local entries
local function Entry(id)
    if not entries then
        entries = {}
        for _, entry in ipairs(Shape.Targets()) do entries[entry.id] = entry end
    end
    return entries[id]
end

-- The family the target `id` draws and whether it keeps its own: the family its row names (an old own setting
-- included), Mixed or Circle the family it follows. MSUF's frames draw the page's family where Paint has no part.
local FAMILY = { Square = "square", Rounded = "rounded", Slanted = "slanted" }
local function Drawn(id)
    local entry = Entry(id)
    local own = entry ~= nil and entry:IsOwn()
    if id == "frames" then return (Shape.Global()), own end
    return own and FAMILY[entry:OwnLabel()] or Shape.Family(id), own
end

-- family: every piece in it with `size` (a family tile), or nil: each piece in what its target draws with that
-- family's strength and the dots of the targets with their own shape (the preview). A bar of MSUF's frames reads its
-- part on a host that hands them out (its strength from a version 2 host, else the page's).
function Scene.Paint(scene, family, size, lean, sample)
    if family then
        for _, piece in ipairs(scene.pieces) do PAINT[piece.kind](piece, family, size, lean) end
        return
    end
    local drawn, frames = scene.drawn, Bridge.FrameShapes()
    for id, dot in pairs(scene.dots) do
        local own
        if sample and sample.target == id then
            drawn[id], own = sample.shape or Shape.Global(), sample.own ~= nil or sample.shape ~= nil
        else
            drawn[id], own = Drawn(id)
        end
        dot:SetShown(own)
    end
    for _, piece in ipairs(scene.pieces) do
        local f, l, s = drawn[piece.target], lean
        if piece.part and frames and not (sample and sample.target == piece.target) then
            local part, _, partLean, strength = frames.Get(piece.part)
            if part ~= "mixed" then f, l, s = part, partLean or lean, strength end
        end
        local trial = sample and sample.target == piece.target and sample
        PAINT[piece.kind](piece, f, s or Shape.Strength(f), l, piece.target, trial)
    end
end
