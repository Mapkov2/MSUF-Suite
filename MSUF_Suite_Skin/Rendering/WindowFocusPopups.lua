local _, NS = ...

-- Popups are occluders, never independent focus targets. Their own native
-- show/hide signals keep this set small without polling cached menu history.
local Popups = {}
NS.WindowFocusPopups = Popups
local Safety, Geometry = NS.Safety, NS.WindowFocusGeometry
local records, visible = setmetatable({}, { __mode = "k" }), {}
local openMenus, shown = {}, {}
local ranks = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
    FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local Changed = function() end
local active = false
local descriptions = setmetatable({}, { __mode = "k" })
local menuManager
local EnsureMenuHooks
local names = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "StackSplitFrame", "DropDownList1", "DropDownList2", "DropDownList3" }

-- MenuTemplateBase discards all attachments on release. Keep a single
-- non-interactive sibling per proxy, never a Surface on the compositor.
local menuSpec = { role = "popup", radius = 6, appearanceToken = "dropdown", resolveFill = NS.DropdownFill,
    motion = false, ownedArt = true, solidScope = "popups" }
local function MenuArt(...)
    for index = 1, select("#", ...) do
        local art = select(index, ...)
        if Safety.Public(art) then
            local atlas = Safety.Read(art, "GetAtlas")
            if atlas == "common-dropdown-bg" or atlas == "common-dropdown-c-bg" then return art end
            if atlas == "common-dropdown-classic-bg" or atlas == "common-dropdown-classic-b-bg" then
                -- Both Classic variants anchor a separate black fill to their frame art.
                for other = 1, select("#", ...) do
                    local fill = select(other, ...)
                    if Safety.Public(fill) and fill ~= art and Safety.Read(fill, "GetObjectType") == "Texture" then
                        local _, anchor = Safety.Call(fill, "GetPoint", 1)
                        if Safety.Public(anchor) and anchor == art then return art, fill end
                    end
                end
            end
        end
    end
end

local function HideBacking(record)
    if not record.art then return end
    record.surface.closedMenu = true
    record.backing:Hide()
    record.backing:ClearAllPoints()
    if Safety.Read(record.art, "GetAlpha") == 0 then Safety.Invoke(record.art, "SetAlpha", record.alpha) end
    if record.fill and Safety.Read(record.fill, "GetAlpha") == 0 then Safety.Invoke(record.fill, "SetAlpha", record.fillAlpha) end
    record.art, record.fill = nil, nil
end

local function ShowBacking(menu, record)
    local db = NS.DB
    if record.art or not db or not db.enabled or db.blizzardWindowsEnabled == false or db.skins.blizzardWindows == false
        or NS.IsCombatLocked() or not Safety.CanDecorate(menu) or not Safety.IsCompositorManaged(menu) then return end
    local art, fill = MenuArt(Safety.Call(menu, "GetRegions"))
    if not art then return end -- Preserve custom menu mixins.
    local alpha, fillAlpha = Safety.Read(art, "GetAlpha"), fill and Safety.Read(fill, "GetAlpha")
    local strata, level = Safety.Read(menu, "GetFrameStrata"), Safety.Read(menu, "GetFrameLevel")
    local scale = Safety.Read(menu, "GetScale")
    if not alpha or alpha == 0 or fill and not fillAlpha or not strata or not level or level < 1 or not scale or scale <= 0 then return end
    local backing = record.backing
    if not backing then
        -- Mirror Blizzard_Menu's parentless proxy: UIParent hides in fullscreen UIs.
        backing = CreateFrame("Frame")
        backing:Hide()
        record.backing = backing
    end
    if record.strata ~= strata then backing:SetFrameStrata(strata) end
    if record.level ~= level or record.strata ~= strata then backing:SetFrameLevel(level - 1) end
    if record.scale ~= scale then backing:SetScale(scale) end
    record.strata, record.level, record.scale = strata, level, scale
    backing:SetPoint("TOPLEFT", menu, "TOPLEFT")
    backing:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT")
    local surface = NS.Surface.Ensure(backing, menuSpec)
    if not surface then backing:ClearAllPoints() return end
    record.surface, surface.closedMenu = surface, nil
    record.art, record.alpha, record.fill, record.fillAlpha = art, alpha, fill, fillAlpha
    Safety.Invoke(art, "SetAlpha", 0)
    if fill then Safety.Invoke(fill, "SetAlpha", 0) end
    backing:Show()
end

local function ReadBounds(frame, record)
    local valid = Geometry.Read(frame, record)
    visible[frame] = valid and record or nil
    if valid then record.empty = nil return end
    local width, height = Safety.Read(frame, "GetWidth"), Safety.Read(frame, "GetHeight")
    record.empty = type(width) == "number" and width <= 0 or type(height) == "number" and height <= 0
end

local function Shown(frame)
    local record = records[frame]
    if not record or Safety.Read(frame, "IsVisible") ~= true then return end
    if openMenus[frame] then ShowBacking(frame, record) end
    if active then
        shown[frame] = record
        ReadBounds(frame, record)
        Changed()
    end
end

local function Hidden(frame)
    if openMenus[frame] then HideBacking(openMenus[frame]) end
    openMenus[frame] = nil
    if records[frame] then records[frame].observing, records[frame].pending = nil, nil end
    if shown[frame] then
        shown[frame], visible[frame] = nil, nil
        Changed()
    end
end

local function RefreshMenus(reset)
    for menu, record in pairs(openMenus) do
        if reset then HideBacking(record) end
        if not record.art and Safety.Read(menu, "IsVisible") == true then ShowBacking(menu, record) end
    end
end

local function Moved(frame)
    if shown[frame] then Changed() end
end

local function Acquired(menu)
    if not Safety.Public(menu) or not menu or Safety.IsForbidden(menu) then return end
    local record = records[menu]
    if not record then
        record = {}
        records[menu] = record
    end
    if not record.observing then
        -- Forever 71346 Menu.lua:1325 calls SetSize inside the protected
        -- category pick. A missing OnSizeChanged would install setter hooks
        -- on this pooled proxy. Only follow existing XML visibility handlers.
        if Safety.Read(menu, "GetScript", "OnShow") then
            Safety.HookScript(menu, "OnShow", Shown)
        else
            record.pending = true
            -- The focus pass may clear pending before the proxy is painted.
            if not NS.IsCombatLocked() and Safety.Read(menu, "IsShown") ~= true then NS.Registry.QueueJob(RefreshMenus) end
            if active then Changed() end
        end
        if Safety.Read(menu, "GetScript", "OnHide") then Safety.HookScript(menu, "OnHide", Hidden) end
        record.observing = true
    end
    openMenus[menu] = record
    Shown(menu)
end

-- QueueGeometry runs after the menu has completed its own layout.
local function MenuChanged()
    if active and next(openMenus) then Changed() end
end

local function Opened(manager, _, description)
    if not Safety.Public(description) then return end
    if description and not descriptions[description] then
        descriptions[description] = true
        description:AddMenuAcquiredCallback(Acquired)
        description:AddMenuReleasedCallback(Hidden)
        description:AddMenuResponseCallback(MenuChanged)
        description:AddMenuChangedCallback(MenuChanged)
    end
    Acquired(manager:GetOpenMenu())
end

EnsureMenuHooks = function()
    if menuManager then return end
    local menu = Safety.Field(_G, "Menu")
    if not Safety.HasMethod(menu, "GetManager") then return end
    local manager = menu.GetManager()
    if not Safety.HasMethod(manager, "OpenMenu") or not Safety.HasMethod(manager, "OpenContextMenu") then return end
    menuManager = manager
    hooksecurefunc(manager, "OpenMenu", Opened)
    hooksecurefunc(manager, "OpenContextMenu", Opened)
end

local function TrackStatic(frame)
    if not active or not frame or Safety.IsForbidden(frame) or not Safety.HasMethod(frame, "HookScript") then return end
    if not records[frame] then
        records[frame] = {}
        Safety.HookScript(frame, "OnShow", Shown)
        Safety.HookScript(frame, "OnHide", Hidden)
        -- GameDialog can confirm purchases. Never use native layout setters
        -- as a fallback here. Show schedules a read after placement and
        -- StaticPopup_Show also rediscovers dialogs that are already open.
        if Safety.Read(frame, "GetScript", "OnSizeChanged") then
            Safety.HookScript(frame, "OnSizeChanged", Moved)
        end
    end
    Shown(frame)
end

-- Only the primary legacy UIDropDownMenu list reaches FocusVeil. Modern
-- menus may arrive there before OpenMenu returns, even without a compositor.
local function TrackMenu(menu)
    if not Safety.Public(menu) or not menu then return end
    if menu == Safety.Field(_G, "DropDownList1") then TrackStatic(menu) else Acquired(menu) end
end

function Popups.Discover()
    if not active then return end
    EnsureMenuHooks()
    if menuManager then Acquired(menuManager:GetOpenMenu()) end
    for frame in pairs(openMenus) do Shown(frame) end
    for index = 1, #names do TrackStatic(Safety.Field(_G, names[index])) end
    TrackMenu(NS.FocusVeil.menu)
end

local function CouldCover(state, frame)
    local rank = ranks[Safety.Read(frame, "GetFrameStrata")]
    local level = Safety.Read(frame, "GetFrameLevel")
    return not rank or type(level) ~= "number" or state.paintRank > rank
        or state.paintRank == rank and state.paintLevel >= level
end

function Popups.Subtract(state)
    -- Reset proxies without an OnShow slot become visible after acquisition.
    for frame, record in pairs(openMenus) do
        if record.pending and Safety.Read(frame, "IsVisible") == true then
            record.pending = nil
            shown[frame] = record
        end
    end
    for frame, rect in pairs(shown) do
        local visibility = Safety.Read(frame, "IsVisible")
        if visibility == false then
            Hidden(frame)
        elseif visibility ~= true then
            if CouldCover(state, frame) then return false end
        else
            ReadBounds(frame, rect)
            if visible[frame] then
                if not Geometry.Subtract(state, rect) then return false end
            elseif not rect.empty and CouldCover(state, frame) then
                -- Unknown shown bounds must still protect a popup from a higher
                -- veil. Lower windows remain safe beneath the native popup strata.
                return false
            end
        end
    end
    return true
end

local function MenuOpened(lease, _, menu)
    TrackMenu(menu)
    if records[menu] then records[menu].lease = lease end
end

local function MenuClosed(lease, menu)
    if menu and records[menu] and records[menu].lease == lease then Hidden(menu) end
end

function Popups.SetActive(value)
    active = value == true
    if not active then
        for frame in pairs(shown) do shown[frame], visible[frame] = nil, nil end
    end
end

function Popups.Initialize(changed)
    Changed = changed
    EnsureMenuHooks()
    if Safety.HasMethod(_G, "StaticPopup_Show") then hooksecurefunc("StaticPopup_Show", Popups.Discover) end
    NS.FocusVeil.SetWindowFocusProvider(MenuOpened, MenuClosed)
    NS.Registry.AddListener(Popups, function(_, domain, key)
        if domain == "profile" or domain == "adapter" and (key == "master" or key == "blizzardWindowsEnabled"
            or key == "blizzardWindows") then RefreshMenus(true) end
    end)
end
