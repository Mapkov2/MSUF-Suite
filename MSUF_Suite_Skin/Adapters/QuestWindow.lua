local _, NS = ...
local Window = {}
NS.QuestWindow = Window

local Safety, Kit, Cosmetics = NS.Safety, NS.AdapterKit, NS.Cosmetics
local OWNER = "blizzardWindows:quest-presentation"
local ROOT_SPEC = Kit.SurfaceSpec("shell", 7, 0, false, true)
local BUTTON_SPEC = { role = "button", allowImplicitProtected = true, regions = { "Left", "Center", "Middle", "Right" } }
local footerButtonSlices = { "Left", "Middle", "Right" }
local pages = {
    QuestFrameRewardPanel = { "QuestRewardScrollFrame", "QuestFrameCompleteQuestButton" },
    QuestFrameDetailPanel = { "QuestDetailScrollFrame", "QuestFrameAcceptButton", "QuestFrameDeclineButton" },
    QuestFrameProgressPanel = { "QuestProgressScrollFrame", "QuestFrameCompleteButton", "QuestFrameGoodbyeButton" },
    QuestFrameGreetingPanel = { "QuestGreetingScrollFrame", "QuestFrameGreetingGoodbyeButton" },
}
local material = { "TopTileStreaks", "PortraitOverlay", "MaterialTopLeft", "MaterialTopRight", "MaterialBotLeft", "MaterialBotRight", "SealMaterialBG" }
local pieces = { "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "TopLeftCorner", "TopRightCorner",
    "BottomLeftCorner", "BottomRightCorner", "Center" }
local owners, bands, backings = {}, {}, {}
local colors = Kit.WeakSet()
local function Tint(texture, r, g, b, a)
    local last = colors[texture]
    if Safety.Public(r) and Safety.Public(g) and Safety.Public(b) and Safety.Public(a) then
        if not last then last = {} colors[texture] = last end
        if last[1] == r and last[2] == g and last[3] == b and last[4] == a then return end
        texture:SetColorTexture(r, g, b, a)
        last[1], last[2], last[3], last[4] = r, g, b, a
    else
        colors[texture] = nil
        texture:SetColorTexture(r, g, b, a)
    end
end
local art = Kit.WeakSet()
local enabled, hooked, status, paints = false, false, "inactive", 0
local paintQueued = false
local Release

local function Enabled()
    local db = NS.DB
    return enabled and db and db.enabled ~= false and db.blizzardWindowsEnabled ~= false
        and (not db.skins or db.skins.blizzardWindows ~= false) and NS.GenericWindows.IsCategoryEnabled("quest")
end

local function Visible()
    return Enabled() and Safety.Read(QuestFrame, "IsVisible") == true
end

local function OurOwner(owner)
    return owner == OWNER or owner == "blizzardWindows" or owners[owner] == true
end

local function Fade(region)
    if not Safety.Public(region) or not region then return end
    local current = Cosmetics.GetOwner(region)
    if current and not OurOwner(current) then return end
    local owner = current or "blizzardWindows"
    if Cosmetics.FadeDecoration(region, owner, OWNER) then art[region] = owner end
end

local function Dress(frame)
    local bg = Safety.Field(frame, "Bg")
    if bg and Kit.ParentIs(bg, frame) then Fade(bg) end
    for _, key in ipairs(material) do Fade(Safety.Field(frame, key)) end
    local nine = Safety.Field(frame, "NineSlice")
    if Safety.Public(nine) and Safety.CanDecorate(nine, not NS.IsCombatLocked()) then
        for _, key in ipairs(pieces) do Fade(Safety.Field(nine, key)) end
    end
end

-- Texture bands have no hit rectangle. The title and portrait live in their
-- native higher-level holders. The bottom band stays behind the real buttons.
local function Band(key, point, offset, height, token)
    local texture = bands[key]
    if not texture then
        texture = QuestFrame:CreateTexture(nil, "ARTWORK", nil, -5)
        local left = point == "TOP" and "TOPLEFT" or "BOTTOMLEFT"
        local right = point == "TOP" and "TOPRIGHT" or "BOTTOMRIGHT"
        texture:SetPoint(left, QuestFrame, left, 2, offset)
        texture:SetPoint(right, QuestFrame, right, -2, offset)
        texture:SetHeight(height)
        bands[key] = texture
    end
    local r, g, b = NS.Theme.GetColor(token)
    Tint(texture, r, g, b, 1)
    if Safety.Read(texture, "IsShown") ~= true then texture:Show() end
end

local function PaintShell()
    local surface = NS.Registry.GetSurface(QuestFrame)
    local spec = surface and surface.spec or ROOT_SPEC
    if spec == ROOT_SPEC then
        if not NS.Surface.Ensure(QuestFrame, spec, nil, true) then return false end
    elseif not NS.Surface.Attach(QuestFrame, spec) then return false end
    Dress(QuestFrame)
    local inset = Safety.Field(QuestFrame, "Inset")
    if Kit.ParentIs(inset, QuestFrame) and Safety.CanDecorate(inset, not NS.IsCombatLocked()) then Dress(inset) end
    Band("title", "TOP", -2, 20, "ink")
    Band("topLine", "TOP", -22, 1, "borderSoft")
    Band("footer", "BOTTOM", 2, 29, "ink")
    Band("bottomLine", "BOTTOM", 31, 1, "borderSoft")
    return true
end

local function PaintFooterButton(page, button)
    if not Kit.ParentIs(button, page) or not Safety.CanDecorate(button, not NS.IsCombatLocked()) then return end
    if NS.IsCombatLocked() then
        for _, key in ipairs(footerButtonSlices) do
            local slice = Safety.Field(button, key)
            if not Safety.Public(slice) or not Kit.ParentIs(slice, button) or not Safety.CanDecorate(slice) then return end
        end
    end
    local owner = NS.ControlSkin.GetOwner(button)
    local painted
    if not owner then painted = NS.ControlSkin.ApplyButton(button, OWNER, BUTTON_SPEC)
    elseif OurOwner(owner) or owner == "uipanel-buttons" then painted = NS.ControlSkin.Refresh(button) end
    if not painted then return end
    for _, key in ipairs(footerButtonSlices) do
        local region = Safety.Field(button, key)
        if Safety.Public(region) and Kit.ParentIs(region, button) and Cosmetics.HideDecoration(region, OWNER) then
            art[region] = OWNER
        end
    end
end

local function PaintPage(page, controls)
    Dress(page)
    -- The native page is wider than the visible NPC window, so constrain its
    -- backing to the shell. Its scroll frame and footer buttons render above it.
    local state = backings[page]
    local shell = NS.Registry.GetSurface(QuestFrame)
    if shell and shell.windowSettings and shell.patternActive then
        if state then
            state.fill:Hide()
            if state.pattern then state.pattern:Hide() end
        end
    else
        if not state then
            state = { fill = page:CreateTexture(nil, "ARTWORK", nil, -5) }
            state.fill:SetPoint("TOPLEFT", QuestFrame, "TOPLEFT", 3, -24)
            state.fill:SetPoint("BOTTOMRIGHT", QuestFrame, "BOTTOMRIGHT", -3, 33)
            backings[page] = state
        end
        local r, g, b, a = NS.Theme.GetColor("background")
        local solid = NS.Theme.IsSolidScope("mapQuests")
        local opacity = solid and 1 or a * NS.Theme.GetMaterialOpacity(NS.Theme.GetMaterial("panel"), "mapQuests")
        Tint(state.fill, r, g, b, opacity)
        if Safety.Read(state.fill, "IsShown") ~= true then state.fill:Show() end
        if state.pattern or (solid and NS.DB.theme.solidTexture and NS.DB.theme.solidTexture ~= "") then
            NS.Geometry.PaintBand(state, page, solid, "ARTWORK", -4, r, g, b)
            if state.pattern then state.pattern:SetShown(state.patternActive) end
        end
    end
    local scroll = Safety.Field(_G, controls[1])
    local bar = scroll and Safety.Field(scroll, "ScrollBar")
    if not NS.IsCombatLocked() and Kit.ParentIs(scroll, page) and Kit.ParentIs(bar, scroll) then
        local state = NS.ScrollBarSkin.GetState(bar)
        if not state then NS.ScrollBarSkin.Apply(bar, OWNER)
        elseif OurOwner(state.owner) then NS.ScrollBarSkin.Refresh(bar) end
    end
    for i = 2, #controls do
        PaintFooterButton(page, Safety.Field(_G, controls[i]))
    end
end

local function Paint()
    if not Visible() then return end
    local locked = NS.IsCombatLocked()
    if locked then NS.CombatGate.RunOrDefer(OWNER, Paint) end
    if not Safety.CanCreateRegions(QuestFrame, not locked) then status = "protected" return end
    if not PaintShell() then status = "surface" return end
    for name, controls in pairs(pages) do
        local page = Safety.Field(_G, name)
        if Kit.ParentIs(page, QuestFrame) and Safety.Read(page, "IsVisible") == true then
            if Safety.CanCreateRegions(page, not locked) then PaintPage(page, controls) end
        end
    end
    if not locked then NS.QuestText.Refresh() end
    NS.QuestRewardCards.Refresh()
    status, paints = "painted", paints + 1
end

local function PaintAfterShow()
    paintQueued = false
    Safety.Dispatch(Paint)
end

function Window.Refresh()
    if Visible() then
        if paintQueued then return end
        paintQueued = true
        C_Timer.After(0, PaintAfterShow)
    elseif enabled and not Enabled() and status == "painted" then NS.Registry.QueueJob(Release) end
end

local function HookWindow()
    if hooked then return end
    Safety.HookScript(QuestFrame, "OnShow", Window.Refresh)
    for name in pairs(pages) do
        local page = Safety.Field(_G, name)
        if Kit.ParentIs(page, QuestFrame) then Safety.HookScript(page, "OnShow", Window.Refresh) end
    end
    hooksecurefunc("QuestFrame_SetMaterial", Window.Refresh)
    NS.Registry.AddListener(Window, function(_, domain)
        if domain == "theme" or domain == "color" or domain == "profile" or domain == "appearance" then
            Window.Refresh()
        end
    end)
    hooked = true
end

function Window.Activate(root, owner)
    if not root or root ~= QuestFrame or not owner then return end
    if not hooked and NS.IsCombatLocked() then
        if not Safety.CanDecorate(root) then return end
        for name in pairs(pages) do
            if not Safety.CanDecorate(Safety.Field(_G, name)) then return end
        end
    end
    owners[owner] = true
    if not enabled then
        enabled, status = true, "waiting"
        HookWindow()
        NS.QuestRewardCards.Enable()
    end
    Window.Refresh()
    return true
end

Release = function()
    if Enabled() then return end
    if NS.IsCombatLocked() then return NS.CombatGate.RunOrDefer(OWNER, Release) end
    for region, owner in pairs(art) do
        Cosmetics.ReleaseDecoration(region, owner, OWNER)
        art[region] = nil
    end
    for _, band in pairs(bands) do band:Hide() end
    for _, state in pairs(backings) do
        state.fill:Hide()
        if state.pattern then state.pattern:Hide() end
    end
    local surface = NS.Registry.GetSurface(QuestFrame)
    if surface and surface.spec == ROOT_SPEC then NS.Surface.SetVisible(QuestFrame, false) end
    NS.ControlSkin.DisableOwner(OWNER)
    NS.ScrollBarSkin.DisableOwner(OWNER)
    if enabled then status = "disabled" end
end

function Window.Deactivate(root, owner)
    if root ~= QuestFrame or not owner then return end
    owners[owner] = nil
    if not enabled or next(owners) then return end
    enabled, status = false, "inactive"
    NS.QuestRewardCards.Disable()
    Release()
end

function Window.GetStatus() return status, paints end
