local _, NS = ...

-- A deliberately small icon primitive. Blizzard remains the owner of item
-- identity and quality: we read its existing IconBorder color and never
-- query item data or replace scripts. Adapters repaint a border after
-- Blizzard's own quality update (a SetItemButtonQuality post-hook, see
-- DeepWindows.InstallItemQualityHook); this module installs no hooks itself.
-- Safe buttons and their exact icon/border regions can be decorated in combat.
-- Protected targets wait for the existing deferred repaint path.
local IconSkin = {
    states = setmetatable({}, { __mode = "k" }),
    owners = {},
}
NS.IconSkin = IconSkin

local WatchSettings = NS.Registry.WatchSettings
local emptySpec = {}
local REPAINT_KEY = "icon-skin:repaint"

-- true, false, or nil when unknown (missing method, forbidden or secret).
local function IsShown(region)
    local shown = NS.Safety.Read(region, "IsShown")
    if shown == nil then return nil end
    return shown == true
end

-- Places the four border lines (top, bottom, left, right) around icon.
-- Thickness is clamped to 1..3 and padding to 0..3 whole pixels.
local function AnchorLines(lines, icon, thickness, padding)
    if not lines or not icon then return end
    thickness = math.max(1, math.min(3, math.floor((tonumber(thickness) or 1) + 0.5)))
    padding = math.max(0, math.min(3, math.floor((tonumber(padding) or 0) + 0.5)))
    local extent = padding + thickness
    local top, bottom, left, right = lines[1], lines[2], lines[3], lines[4]
    for index = 1, 4 do lines[index]:ClearAllPoints() end

    top:SetPoint("BOTTOMLEFT", icon, "TOPLEFT", -extent, padding)
    top:SetPoint("BOTTOMRIGHT", icon, "TOPRIGHT", extent, padding)
    top:SetHeight(thickness)
    bottom:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", -extent, -padding)
    bottom:SetPoint("TOPRIGHT", icon, "BOTTOMRIGHT", extent, -padding)
    bottom:SetHeight(thickness)
    left:SetPoint("TOPRIGHT", icon, "TOPLEFT", -padding, extent)
    left:SetPoint("BOTTOMRIGHT", icon, "BOTTOMLEFT", -padding, -extent)
    left:SetWidth(thickness)
    right:SetPoint("TOPLEFT", icon, "TOPRIGHT", padding, extent)
    right:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", padding, -extent)
    right:SetWidth(thickness)
end
-- Shared with the options preview so it draws the same border.
IconSkin.AnchorLines = AnchorLines

-- Item updates repaint a border many times per second (every BAG_UPDATE
-- reaches every bag button), so the lines are anchored again only when the
-- icon, thickness or padding changed, and recoloured or shown only when the
-- colour or visibility changed.
local function Layout(state, theme)
    local thickness, padding = theme.iconBorderThickness, theme.iconBorderPadding
    if state.anchoredIcon == state.icon and state.anchoredThickness == thickness
        and state.anchoredPadding == padding then
        return
    end
    AnchorLines(state.lines, state.icon, thickness, padding)
    state.anchoredIcon, state.anchoredThickness, state.anchoredPadding = state.icon, thickness, padding
end

local function Paint(state, theme)
    local style = theme.iconBorderStyle or NS.Defaults.theme.iconBorderStyle
    local visible = state.enabled ~= false and style ~= "off" and IsShown(state.icon) ~= false
    local r, g, b, a
    -- The faded native border still carries Blizzard's live quality color,
    -- unless the adapter said its native border carries no quality. Its alpha
    -- is suppressed to zero by Cosmetics.Fade, so read only RGB here.
    if visible and style == "quality" and state.nativeQuality and IsShown(state.nativeBorder) == true then
        r, g, b = NS.Safety.ReadColor(state.nativeBorder, "GetVertexColor")
        if r then a = 1 end
    end
    state.usesThemeBorder = r == nil
    if not r then
        r, g, b, a = NS.Theme.GetColor("iconBorder")
    end
    a = a * (tonumber(theme.iconBorderOpacity) or 1)
    local painted, lines = state.painted, state.lines
    if painted[1] ~= r or painted[2] ~= g or painted[3] ~= b or painted[4] ~= a then
        for index = 1, #lines do lines[index]:SetColorTexture(r, g, b, a) end
        painted[1], painted[2], painted[3], painted[4] = r, g, b, a
    end
    if state.linesShown ~= visible then
        for index = 1, #lines do
            if visible then lines[index]:Show() else lines[index]:Hide() end
        end
        state.linesShown = visible
    end
end

-- All target regions remain safe before layout or paint; protected targets
-- wait for one repaint after combat.
local RefreshAll

local function RefreshState(state)
    if not state then return false end
    local theme = NS.DB and NS.DB.theme or NS.Defaults.theme
    local combat = NS.IsCombatLocked()
    if not NS.Safety.CanCreateRegions(state.button, not combat)
        or not NS.Safety.CanDecorate(state.icon, not combat) or not NS.Safety.CanDecorate(state.nativeBorder, not combat) then
        if combat then NS.CombatGate.RunOrDefer(REPAINT_KEY, RefreshAll) end
        return false
    end
    Layout(state, theme)
    Paint(state, theme)
    return true
end

local deferredIcons = setmetatable({}, { __mode = "k" })

local function FlushClosedRoot(root)
    local bucket = deferredIcons[root]
    if not bucket then return end
    deferredIcons[root] = nil
    for button in pairs(bucket) do
        local state = IconSkin.states[button]
        if state and state.enabled ~= false then RefreshState(state) end
    end
end

if NS.Registry.RegisterRootFlush then NS.Registry.RegisterRootFlush(FlushClosedRoot) end

RefreshAll = function()
    local deferClosed = not (NS.DB and NS.DB.enabled == false)
    local closedRoot = deferClosed and NS.Registry.ClosedWindowRoot or nil
    local known = closedRoot and NS.Registry.ClosedCache() or nil
    for button, state in pairs(IconSkin.states) do
        local root = closedRoot and closedRoot(button, known) or nil
        if root then
            local bucket = deferredIcons[root]
            if not bucket then
                bucket = setmetatable({}, { __mode = "k" })
                deferredIcons[root] = bucket
            end
            bucket[button] = true
        else
            RefreshState(state)
        end
    end
end

-- The border settings RefreshState reads. Borders repaint only for these
-- (see Registry.WatchSettings), once per frame however many settings a
-- slider drag writes.
local BORDER_SETTINGS = {
    appearance = {
        iconBorderStyle = true,
        iconBorderThickness = true,
        iconBorderPadding = true,
        iconBorderOpacity = true,
    },
    color = { iconBorder = true },
}

local function CreateLines(button, icon)
    local lines = {
        button:CreateTexture(nil, "OVERLAY", nil, 1),
        button:CreateTexture(nil, "OVERLAY", nil, 1),
        button:CreateTexture(nil, "OVERLAY", nil, 1),
        button:CreateTexture(nil, "OVERLAY", nil, 1),
    }
    AnchorLines(lines, icon, 1, 0)
    return lines
end

function IconSkin.Apply(button, owner, spec)
    spec = spec or emptySpec
    local allowProtected = spec.allowImplicitProtected == true and not NS.IsCombatLocked()
    if not NS.Safety.CanCreateRegions(button, allowProtected) then
        return nil, "protected"
    end
    local icon = spec.icon or button.Icon or button.icon or button.IconTexture
    local nativeBorder = spec.nativeBorder or button.IconBorder or button.iconBorder
    if not icon or not nativeBorder or type(button.CreateTexture) ~= "function" then
        return nil, "unsupported"
    end

    if not NS.Safety.CanDecorate(icon, allowProtected) or not NS.Safety.CanDecorate(nativeBorder, allowProtected) then
        return nil, "protected"
    end
    local state = IconSkin.states[button]
    if state and state.enabled ~= false and state.owner ~= owner then
        return nil, "already owned"
    end
    if not NS.Cosmetics.Fade(nativeBorder, owner) then return nil, "native" end
    if not state then
        state = {
            button = button,
            lines = CreateLines(button, icon),
            painted = {},
        }
        IconSkin.states[button] = state
    end
    state.icon = icon
    state.nativeBorder = nativeBorder
    -- false: the native border is decorative art, not a quality colour.
    state.nativeQuality = spec.nativeQuality ~= false
    state.owner = owner
    state.enabled = true
    local owned = IconSkin.owners[owner]
    if not owned then
        owned = setmetatable({}, { __mode = "k" })
        IconSkin.owners[owner] = owned
    end
    owned[button] = true
    WatchSettings(RefreshAll, BORDER_SETTINGS)
    RefreshState(state)
    return state
end

function IconSkin.DisableOwner(owner)
    local owned = IconSkin.owners[owner]
    if not owned then return false end
    for button in pairs(owned) do
        local state = IconSkin.states[button]
        if state and state.owner == owner then
            state.enabled = false
            for index = 1, #state.lines do state.lines[index]:Hide() end
            state.linesShown = false
        end
    end
    IconSkin.owners[owner] = nil
    return true
end

-- Repaints the border of a button IconSkin owns from its native border, for
-- a quality update; in combat too on safe targets (see RefreshState).
function IconSkin.Repaint(button)
    local state = IconSkin.states[button]
    if not state or state.enabled == false then return false end
    return RefreshState(state)
end

function IconSkin.GetState(button)
    return IconSkin.states[button]
end

function IconSkin.GetOwner(button)
    local state = IconSkin.states[button]
    return state and state.enabled ~= false and state.owner or nil
end
