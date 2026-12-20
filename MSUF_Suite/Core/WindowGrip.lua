local _, NS = ...

-- The grip borrows a window's hit area and preserves its original artwork in automatic mode.
local Grip = {}
NS.WindowGrip, NS.Suite.WindowGrip = Grip, Grip

local records = setmetatable({}, { __mode = "k" })
local choices = { "automatic", "classic", "angles", "diagonals" }
local valid = {}
for _, style in ipairs(choices) do valid[style] = true end
Grip.Choices = choices

function Grip.Normalize(style)
    return valid[style] and style or "automatic"
end

local CLASSIC = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-"
local function Paint(button)
    local art = records[button]
    if not art.mode then return end
    local down, hover = art.down, art.hover
    if art.mode == "classic" then
        art.classic:SetTexture(CLASSIC .. (down and "Down" or hover and "Highlight" or "Up"))
    else
        local r, g, b = NS.Skin.GetWindowGripColor()
        local alpha = down and 1 or hover and .95 or .78
        local regions = art.mode == "angles" and art.angles or art.diagonals
        for index = 1, #regions do regions[index]:SetColorTexture(r, g, b, alpha) end
    end
end

local function Enter(button)
    records[button].hover = true
    Paint(button)
end
local function Leave(button)
    local art = records[button]
    art.hover, art.down = nil, nil
    Paint(button)
end
local function Press(button, mouse)
    if mouse ~= "LeftButton" then return end
    records[button].down = true
    Paint(button)
end
local function Release(button)
    records[button].down = nil
    Paint(button)
end

local function HookStates(button, art)
    if art.hooked then return end
    art.hooked = true
    button:HookScript("OnEnter", Enter)
    button:HookScript("OnLeave", Leave)
    button:HookScript("OnMouseDown", Press)
    button:HookScript("OnMouseUp", Release)
    button:HookScript("OnHide", Leave)
end

local function Bar(button, anchor, width, height, offset)
    local texture = button:CreateTexture(nil, "OVERLAY", nil, 2)
    texture:SetSize(width, height)
    texture:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -offset, offset)
    return texture
end

local function Angles(button, anchor)
    local parts = {}
    local scale = math.min(1, anchor:GetHeight() / 16)
    for index = 1, 3 do
        local length, offset = index * 4 * scale, (3 + (3 - index) * 3) * scale
        parts[#parts + 1] = Bar(button, anchor, length, 1, offset)
        parts[#parts + 1] = Bar(button, anchor, 1, length, offset)
    end
    return parts
end

local function Diagonals(button, anchor)
    local parts = {}
    local scale = math.min(1, anchor:GetHeight() / 16)
    local offset = 4 * scale
    for index = 1, 2 do
        local line = button:CreateLine(nil, "OVERLAY", nil, 2)
        local span = index * 4 * scale
        line:SetThickness(1)
        line:SetStartPoint("BOTTOMRIGHT", anchor, -offset - span, offset)
        line:SetEndPoint("BOTTOMRIGHT", anchor, -offset, offset + span)
        parts[index] = line
    end
    return parts
end

local DRAWN = { "angles", "diagonals" }
local function ShowArt(art, shown)
    if art.classic then art.classic:SetShown(shown and art.mode == "classic") end
    for _, name in ipairs(DRAWN) do
        local parts = art[name]
        if parts then
            for index = 1, #parts do parts[index]:SetShown(shown and art.mode == name) end
        end
    end
end

local function SetOriginal(button, art, visible)
    if art.sample then return end
    if not visible then
        art.original = art.original or { button:GetNormalTexture(), button:GetHighlightTexture(), button:GetPushedTexture() }
        art.alpha = {}
        for index, part in pairs(art.original) do
            art.alpha[index] = part:GetAlpha()
            part:SetAlpha(0)
        end
    elseif art.alpha then
        for index, part in pairs(art.original) do part:SetAlpha(art.alpha[index]) end
        art.alpha = nil
    end
end

local function Update(button, art, style)
    local mode = art.fixed or style
    if mode == "automatic" then mode = art.sample and "classic" or nil end
    if mode ~= art.mode then
        if art.mode == nil or mode == nil then SetOriginal(button, art, mode == nil) end
        art.mode = mode
        local anchor = art.anchor or button
        if mode == "classic" and not art.classic then
            art.classic = button:CreateTexture(nil, "OVERLAY", nil, 2)
            art.classic:SetAllPoints(anchor)
        elseif mode == "angles" and not art.angles then art.angles = Angles(button, anchor)
        elseif mode == "diagonals" and not art.diagonals then art.diagonals = Diagonals(button, anchor) end
        ShowArt(art, mode ~= nil)
        if mode then HookStates(button, art) end
    end
    Paint(button)
end

local function DeferRefresh()
    NS.AppearancePrimitives.CombatGate.RunOrDefer("suiteWindowGrip", Grip.Refresh)
end

function Grip.Refresh()
    if NS.AppearancePrimitives.IsCombatLocked() then return DeferRefresh() end
    local style = NS.Skin.GetWindowGripStyle()
    for button, art in pairs(records) do Update(button, art, style) end
end

local function Bind(button, art)
    if records[button] then return end
    records[button] = art
    local style = NS.Skin.GetWindowGripStyle()
    if style == "automatic" and not art.sample then return end
    if NS.AppearancePrimitives.IsCombatLocked() then return DeferRefresh() end
    Update(button, art, style)
end

function Grip.Bind(button, original, anchor)
    Bind(button, { original = original, anchor = anchor })
end

function Grip.PaintSample(button)
    local art = records[button]
    if art and art.sample then Update(button, art, NS.Skin.GetWindowGripStyle()) end
end

function Grip.Sample(button, style, anchor)
    Bind(button, { sample = true, fixed = style, anchor = anchor })
end
