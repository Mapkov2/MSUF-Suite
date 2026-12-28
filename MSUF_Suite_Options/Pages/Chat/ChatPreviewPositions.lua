local _, P = ...
local R, ID = {}, "chat"
P.ChatPreviewPositions = R

-- Where Blizzard keeps the window while the Suite does not anchor it: the
-- live window's bottom left in its own units (a read-only replica of Chat's
-- C.CaptureWindowPosition; nothing is written to the live frame).
function R.NativeWindow()
    local frame, parent, Finite = ChatFrame1, UIParent, P.Suite.Finite
    local left, bottom, scale = frame:GetLeft(), frame:GetBottom(), frame:GetEffectiveScale()
    local uiLeft, uiBottom, uiScale = parent:GetLeft(), parent:GetBottom(), parent:GetEffectiveScale()
    if not (Finite(left) and Finite(bottom) and Finite(scale) and scale > 0 and Finite(uiLeft) and Finite(uiBottom)
        and Finite(uiScale) and uiScale > 0) then return nil end
    return left - uiLeft * uiScale / scale, bottom - uiBottom * uiScale / scale
end

local function BuildElements()
    R.elements = {
        -- The window's X/Y take the anchor like MSUF Edit Mode does: a move turns
        -- "Keep the main chat window at a fixed position" on in the same write.
        { prefix = "window", label = "Chat window", section = "window", control = "lockWindowPosition", lock = "lockWindowPosition" },
        { prefix = "messageText", label = "Message text", section = "text", control = "fontSize", followRegion = "lines" },
        { prefix = "tab", label = "Tabs", section = "tabs", control = "tabHeight", region = "tabGroup" },
        { prefix = "input", label = "Input line", section = "input", control = "inputWidth", region = "input" },
        { prefix = "copyButton", label = "Copy", section = "tools", control = "copyMessages", gate = "copyMessages" },
    }
    local ICON_LABELS = { "Friends", "Channels and voice", "Text to speech", "Chat menu", "Newest messages", "Dungeon portals", "Durability" }
    for index, label in ipairs(ICON_LABELS) do
        R.elements[#R.elements + 1] = { prefix = "sidebarButton" .. index, label = label, section = "sidebar",
            control = "sidebarButton" .. index .. "Moved", gate = "sidebarPanel", icon = index }
    end
    R.keys = {}
    for _, spec in ipairs(R.elements) do
        R.keys[spec.prefix .. "X"], R.keys[spec.prefix .. "Y"] = spec, spec
    end
end

function R.Initialize()
    if R.elements then return end
    BuildElements()

    function R.Allowed(spec)
        if not spec.prefix then return false end
        local rule = P.catalog[ID].rules[spec.gate or spec.lock or spec.prefix .. "X"]
        return not P.Combat() and (not spec.gate or P.Get(ID, spec.gate) == true)
            and P.RuleEnabled(ID, rule)
            and (not spec.icon or P.Get(ID, "panelAlpha") > 0)
    end

    function R.Read(ui, spec)
        if not spec.prefix then return 0, 0 end
        if spec.lock and not P.Get(ID, spec.lock) then
            local x, y = R.NativeWindow()
            if x then return x, y end
        end
        if spec.icon and not P.Get(ID, spec.prefix .. "Moved") then
            local region, sidebar = ui.parts.icons[spec.icon], ui.parts.sidebar
            local x, y = region:GetCenter()
            local sx, sy = sidebar:GetCenter()
            if P.Suite.Finite(x) and P.Suite.Finite(y) and P.Suite.Finite(sx) and P.Suite.Finite(sy) then return x - sx, y - sy end
        end
        return P.Get(ID, spec.prefix .. "X"), P.Get(ID, spec.prefix .. "Y")
    end

    function R.Write(spec, x, y, editUI)
        if not R.Allowed(spec) or not P.Suite.Finite(x) or not P.Suite.Finite(y) then return false end
        local anchor = spec.lock or spec.icon and spec.prefix .. "Moved"
        local fixed = anchor and P.Get(ID, anchor)
        -- Exact fields show rounded offsets. First placement needs both axes, later edits must not rewrite the untouched one.
        -- A drag has already moved an automatic icon when it commits, so only compare live geometry for field edits.
        if fixed or anchor and editUI then
            local oldX, oldY = R.Read(editUI, spec)
            local keepX, keepY = math.floor(x + .5) == math.floor(oldX + .5), math.floor(y + .5) == math.floor(oldY + .5)
            if keepX and keepY then return false end
            if fixed and keepX then x = nil end
            if fixed and keepY then y = nil end
        end
        local rules, values = P.catalog[ID].rules, {}
        for axis, value in pairs({ X = x, Y = y }) do
            local key = spec.prefix .. axis
            local rule = rules[key]
            if rule.step == 1 then value = math.floor(value + .5) end
            values[key] = math.max(rule.min, math.min(rule.max, value))
        end
        if anchor and not fixed then values[anchor] = true end
        return P.SetMany(ID, values)
    end

    function R.Reset(spec)
        if not R.Allowed(spec) then return false end
        local rules, prefix = P.catalog[ID].rules, spec.prefix
        local values = { [prefix .. "X"] = rules[prefix .. "X"].default, [prefix .. "Y"] = rules[prefix .. "Y"].default }
        if spec.icon then values[prefix .. "Moved"] = false end
        -- As Edit Mode's reset: Blizzard places the window again.
        if spec.lock then values[spec.lock] = rules[spec.lock].default end
        return P.SetMany(ID, values)
    end

end

-- The screen map of the selected chat window: the screen, the window at its X/Y (its bottom left corner, counted from the
-- screen's), a line for each offset, and an outline around all the chat draws (the preview's stage: tabs, sidebar, input).
local MAP_WIDTH = 112
local function BuildMap(ui)
    local map = CreateFrame("Frame", nil, ui.viewport)
    map:SetPoint("BOTTOMLEFT", ui.viewport, "BOTTOMLEFT", 6, 6)
    map:SetFrameLevel(ui.stage:GetFrameLevel() + 40)
    local accent = P.T.colors.accent or P.T.colors.text
    local function Fill(layer, r, g, b, a)
        local region = map:CreateTexture(nil, layer)
        region:SetColorTexture(r, g, b, a)
        return region
    end
    Fill("BACKGROUND", .55, .62, .72, .9):SetAllPoints(map)
    local screen = Fill("BORDER", .03, .04, .06, 1)
    screen:SetPoint("TOPLEFT", map, "TOPLEFT", 1, -1)
    screen:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -1, 1)
    map.total = Fill("ARTWORK", accent[1], accent[2], accent[3], .3)
    map.window = Fill("OVERLAY", accent[1], accent[2], accent[3], .9)
    map.across, map.up = Fill("OVERLAY", 1, .82, .35, 1), Fill("OVERLAY", 1, .82, .35, 1)
    ui.screenMap = map
    return map
end

-- dx, dy: how far a running drag has moved the window; the outline keeps the room it had around it at rest.
function R.PaintMap(ui, handle, dx, dy)
    local map, Finite = ui.screenMap, P.Suite.Finite
    if not handle or handle.spec.prefix ~= "window" then
        if map then map:Hide() end
        return
    end
    map = map or BuildMap(ui)
    local screenWidth, screenHeight = UIParent:GetSize()
    local unit = MAP_WIDTH / screenWidth
    local mapHeight = screenHeight * unit
    map:SetSize(MAP_WIDTH, mapHeight)
    local scale = ChatFrame1:GetEffectiveScale() / UIParent:GetEffectiveScale() * unit
    local x, y = R.Read(ui, handle.spec)
    x, y = (x + (dx or 0)) * scale, (y + (dy or 0)) * scale
    local sample, stage = ui.parts.sample, ui.stage
    local width, height = sample:GetWidth() * scale, sample:GetHeight() * scale
    local function Put(region, left, bottom, w, h)
        -- Intersect each piece with the screen inside the one-pixel border, even while dragging offscreen.
        local right, top = math.min(MAP_WIDTH - 1, left + w), math.min(mapHeight - 1, bottom + h)
        left, bottom = math.max(1, left), math.max(1, bottom)
        if right <= left or top <= bottom then region:Hide() return end
        region:ClearAllPoints()
        region:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", left, bottom)
        region:SetSize(right - left, top - bottom)
        region:Show()
    end
    Put(map.window, x, y, width, height)
    Put(map.across, 0, y, x, 1)
    Put(map.up, x, 0, 1, y)
    if dx then
        if map.around then Put(map.total, x - map.before, y - map.below, map.around, map.tall) end
        return
    end
    -- The stage around the window, measured in the preview's own scale.
    local left, bottom, w, h = sample:GetRect()
    local allLeft, allBottom, allWidth, allHeight = stage:GetRect()
    local whole = Finite(left) and Finite(bottom) and Finite(w) and Finite(h) and Finite(allLeft) and Finite(allBottom)
        and Finite(allWidth) and Finite(allHeight)
    map.around = nil
    if whole then
        local ratio = stage:GetEffectiveScale() / sample:GetEffectiveScale()
        local before, below = math.max(0, left - allLeft * ratio), math.max(0, bottom - allBottom * ratio)
        map.before, map.below = before * scale, below * scale
        map.around, map.tall = math.max(w + before, allWidth * ratio) * scale, math.max(h + below, allHeight * ratio) * scale
        Put(map.total, x - map.before, y - map.below, map.around, map.tall)
    else map.total:Hide() end
    map:Show()
end

-- The X/Y keys are registry geometry (ChatRegistryData.lua): the editor's
-- search and old links select their element in the preview
-- (ChatEditorPreview.SelectInPreview); the exact values are the selection bar's.
