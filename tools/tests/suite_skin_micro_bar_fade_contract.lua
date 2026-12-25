-- "Show Micro Bar: mouseover" and "Show only below 100% health" hide the
-- owned Micro Bar by alpha alone. What the player sees is checked here: the
-- drawn alpha of every painted button layer, its own alpha times that of its
-- parents until a region ignores them (SetIgnoreParentAlpha), as
-- Blizzard_PlayerChoiceOptionBase.lua keeps a text on a button at alpha 0.
-- Real defaults, settings writer, owned bar, button skin and overlay.
local root = assert(arg[1], "Suite root required")
local checks, client = 0, nil
local function Check(value, message)
    assert(value, client .. ": " .. message)
    checks = checks + 1
end
local function Noop() end
local function Yes() return true end

securecallfunction = function(callback, ...) return callback(...) end
hooksecurefunc = function(target, method, post)
    if type(target) == "string" then target, method, post = _G, target, method end
    local original = assert(target[method], "hook target missing: " .. tostring(method))
    target[method] = function(...) original(...) post(...) end
end

-- Health percentages may be secret: only a native setter reads one.
local secretMeta = {}
for _, operation in ipairs({ "__eq", "__lt", "__le", "__add", "__sub", "__mul", "__div", "__unm", "__concat" }) do
    secretMeta[operation] = function() error("Lua used a secret value: " .. operation) end
end
local function Secret(value) return setmetatable({ secret = value }, secretMeta) end
issecretvalue = function(value) return type(value) == "table" and getmetatable(value) == secretMeta end

-- Widgets -------------------------------------------------------------------
local created, flagWrites, locked = {}, 0, false
local Methods = {}
local widgetMeta = { __index = function(_, key)
    if Methods[key] then return Methods[key] end
    if type(key) == "string" and (key:match("^Set%u") or key:match("^Clear%u") or key:match("^Enable%u")
        or key:match("^Register%u") or key:match("^Unregister%u")) then return Noop end
end }
local function New(kind, name, parent)
    local widget = setmetatable({ kind = kind, name = name, parent = parent, shown = true, alpha = 1,
        vertexAlpha = 1, scripts = {}, events = {} }, widgetMeta)
    if name then _G[name] = widget end
    return widget
end
function Methods:GetName() return self.name end
function Methods:GetObjectType() return self.kind end
function Methods:IsForbidden() return false end
function Methods:IsProtected() return false, false end
function Methods:GetParent() return self.parent end
function Methods:SetParent(parent) self.parent = parent end
function Methods:GetScale() return 1 end
function Methods:GetEffectiveScale() return 1 end
function Methods:GetWidth() return 28 end
function Methods:GetHeight() return 28 end
function Methods:GetCenter() return 900, 60 end
function Methods:GetScaledRect() return 880, 40, 40, 40 end
function Methods:GetFrameLevel() return 1 end
function Methods:IsShown() return self.shown end
function Methods:Show() self.shown = true end
function Methods:Hide() self.shown = false end
function Methods:SetShown(shown) self.shown = shown == true end
function Methods:GetAlpha() return self.alpha end
function Methods:SetAlpha(alpha) self.alpha = issecretvalue(alpha) and alpha.secret or alpha end
function Methods:SetIgnoreParentAlpha(ignore)
    assert(type(ignore) == "boolean", "SetIgnoreParentAlpha takes a boolean")
    flagWrites = flagWrites + 1
    self.ignoresParent = ignore
end
-- A texture has one alpha, which SetVertexColor writes as SetAlpha does. A gradient keeps its
-- own colors and alpha in the corners and multiplies with both.
function Methods:SetVertexColor(r, _, _, alpha) self.tint, self.alpha = r, alpha or 1 end
function Methods:SetGradient(_, color) self.corner, self.vertexAlpha = color.r, color.a end
function Methods:CreateTexture() return New("Texture", nil, self) end
function Methods:CreateMaskTexture() return New("MaskTexture", nil, self) end
function Methods:CreateFontString() return New("FontString", nil, self) end
function Methods:AddMaskTexture() end
function Methods:RemoveMaskTexture() end
function Methods:HasScript() return true end
function Methods:SetScript(script, handler) self.scripts[script] = handler end
function Methods:GetScript(script) return self.scripts[script] end
function Methods:HookScript(script, handler)
    local original = self.scripts[script]
    self.scripts[script] = original and function(...) original(...) handler(...) end or handler
end
function Methods:RegisterEvent(event) self.events[event] = true end
function Methods:RegisterUnitEvent(event) self.events[event] = true end
function Methods:UnregisterEvent(event) self.events[event] = nil end
function Methods:IsMouseOver() return self.hovered == true end
function Methods:IsEnabled() return self.disabled ~= true end
function Methods:GetButtonState() return "NORMAL" end

local function Drawn(region)
    local node = region
    while node do
        if not node.shown then return 0 end
        node = node.parent
    end
    local alpha = region.alpha * region.vertexAlpha
    node = region
    while node.parent and not node.ignoresParent do
        node = node.parent
        alpha = alpha * node.alpha
    end
    return alpha
end

-- Client --------------------------------------------------------------------
local queue = {}
local function RunTimers()
    while queue[1] do
        local jobs = queue
        queue = {}
        for _, job in ipairs(jobs) do if not job.cancelled then job.callback(job) end end
    end
end
C_Timer = {
    NewTimer = function(_, callback)
        local job = { callback = callback, Cancel = function(self) self.cancelled = true end }
        queue[#queue + 1] = job
        return job
    end,
    After = function(_, callback) queue[#queue + 1] = { callback = function() callback() end } end,
}
CreateFrame = function(kind, name, parent)
    local frame = New(kind or "Frame", name, parent)
    created[#created + 1] = frame
    return frame
end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
InCombatLockdown = function() return locked end
FrameUtil = { SetParentMaintainRenderLayering = function(frame, parent) frame:SetParent(parent) end }
RegisterStateDriver, UnregisterStateDriver, SetPortraitTexture = Noop, Noop, Noop
debugprofilestop = function() return 0 end
IsInInstance = function() return false, "none" end
C_Housing = { IsInsideHouseOrPlot = function() return false end }
C_GameRules = { GetGameRuleAsFloat = function() return 1 end }
Enum = { GameRule = { MicrobarScale = 7 }, LuaCurveType = { Step = 1 } }
C_CurveUtil = { CreateCurve = function()
    local curve = { SetType = Noop }
    function curve:AddPoint(x, y) self[#self + 1] = { x, y } end
    return curve
end }
local health = 1
UnitHealthPercent = function(_, _, curve)
    local result = curve[1][2]
    for _, point in ipairs(curve) do if health >= point[1] then result = point[2] end end
    return Secret(result)
end
GridLayoutUtil = { CreateStandardGridLayout = function() return {} end,
    CreateVerticalGridLayout = function() return {} end, ApplyGridLayout = Noop }
AnchorUtil = { CreateAnchor = function() return {} end }
EditModeSystemMixin = { IsInDefaultPosition = Yes }
local editCallbacks = {}
EventRegistry = {
    RegisterCallback = function(_, event, callback, owner) editCallbacks[event] = function() callback(owner) end end,
    UnregisterCallback = function(_, event) editCallbacks[event] = nil end,
}
EditModeManagerFrame = { IsEditModeActive = function() return false end }

local function MicroButton(name, index)
    local button = New("Button", name, MicroMenu)
    button.layoutIndex = index
    for _, key in ipairs({ "Background", "PushedBackground" }) do button[key] = New("Texture", nil, button) end
    for _, state in ipairs({ "Normal", "Highlight", "Pushed", "Disabled" }) do
        local texture = New("Texture", nil, button)
        button["Get" .. state .. "Texture"] = function() return texture end
    end
    for _, method in ipairs({ "SetNormal", "SetPushed", "OnEnable", "OnDisable", "UpdateTabard" }) do
        button[method] = Noop
    end
    return button
end

-- Suite ---------------------------------------------------------------------
local LAYERS = { "plate", "fill", "edge", "icon" }

local function Session(forever)
    created, queue, locked, health = {}, {}, false, 1
    LoadMicroButtonTextures, MicroMenuBar_SetFullScreenFrame, MicroMenuBar_ClearFullScreenFrame = Noop, Noop, Noop
    UIParent = New("Frame", "UIParent")
    MicroMenuContainer = New("Frame", "MicroMenuContainer", UIParent)
    MicroMenuContainer.Layout = Noop
    MicroMenu = New("Frame", "MicroMenu", MicroMenuContainer)
    MicroMenu.isHorizontal, MicroMenu.stride, MicroMenu.numButtons = true, 12, 3
    MicroMenu.childXPadding, MicroMenu.childYPadding = 0, 0
    MicroMenu.layoutFramesGoingRight, MicroMenu.layoutFramesGoingUp = true, false
    for _, method in ipairs({ "UpdateScale", "AnchorToMenuContainer", "CacheLayoutSettings", "Layout",
        "UpdateHelpTicketButtonAnchor", "ResetMicroMenuPosition", "OverrideMicroMenuPosition" }) do
        MicroMenu[method] = Noop
    end
    HousingMicroButton = nil
    local buttons = { MicroButton("QuestLogMicroButton", 1), MicroButton("LFDMicroButton", 2),
        MicroButton(forever and "LegacyMicroButton" or "AchievementMicroButton", 3) }
    function MicroMenu:GetChildren() return unpack(buttons) end
    function MicroMenu:GetLayoutChildren() return buttons end

    local core = {}
    local NS = {
        path = "Interface\\AddOns\\MSUF_Suite_Skin\\",
        L = setmetatable({}, { __index = function(_, key) return key end }),
        Client = { isForever = forever, isMainline = not forever, SupportsEvent = Yes },
        IsCombatLocked = function() return locked end,
        SuiteCore = function() return core end,
        Clamp = function(value, low, high) return math.max(low, math.min(high, tonumber(value) or low)) end,
        IsListed = function(list, value)
            for _, entry in ipairs(list) do if entry == value then return true end end
            return false
        end,
        Surface = { Attach = function() return {} end, SetVisible = Noop },
        BlizzardYellow = { TrackFrame = Noop },
        Geometry = { ConfigureShape = Noop, Resolve = function(_, result)
            result = result or {}
            result.fill, result.edge, result.hoverEdge = "fill", "edge", "edge"
            return result
        end },
        Theme = {
            NotifyColor = Noop,
            GetColor = function(key)
                local shade = key == "border" and .3 or 1
                return shade, shade, shade, 1
            end,
            GetColorTable = function() return { .1, .1, .1, 1 } end,
            ReuseColor = function(_, r, g, b, a) return CreateColor(r, g, b, a) end,
            GetMaterialOpacity = function() return 1 end, IsSolidScope = function() return false end,
            GetMaterial = function() return { from = "a", to = "b", border = "border" } end,
            GetBorderOpacity = function() return 1 end,
        },
    }
    dofile(root .. "/tools/tests/suite_test_support.lua").HostBridgeGetters(root, core)
    local function Load(file) assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS) end
    Load("Core/Defaults.lua")
    NS.DB = { icons = { microMenu = NS.Defaults.icons.microMenu }, skins = { microMenu = true },
        theme = { gradient = false } }
    for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "../MSUF_Suite/Appearance/CombatGate.lua",
        "Core/Registry.lua", "Rendering/MicroMenuPerformance.lua", "Rendering/MicroMenuVisual.lua",
        "Adapters/AdapterKit.lua", "Adapters/OwnedMicroBarLayout.lua", "Adapters/OwnedMicroBarVisibility.lua",
        "Adapters/OwnedMicroBarEditMode.lua", "Adapters/OwnedMicroBar.lua", "Adapters/MicroMenuStates.lua",
        "Adapters/MicroButtonAppearance.lua", "Adapters/MicroMenu.lua", "Adapters/MicroMenuSettings.lua" }) do
        Load(file)
    end
    return NS, core, buttons
end

local function FireHealth(value)
    health = value
    for _, frame in ipairs(created) do
        if frame.events.UNIT_HEALTH then frame.scripts.OnEvent(frame, "UNIT_HEALTH", "player") end
    end
end

local function Run(forever)
    local NS, core, buttons = Session(forever)
    local Skin, Visual = NS.MicroMenuSkin, NS.MicroMenuVisual

    -- The strongest layer of one button, or of all of them.
    local function Seen(button)
        local strongest = 0
        for _, key in ipairs(LAYERS) do strongest = math.max(strongest, Drawn(Visual.GetState(button)[key])) end
        return strongest
    end
    local function Hidden(message)
        for _, button in ipairs(buttons) do
            Check(Seen(button) == 0, message .. ": " .. button.name .. " is drawn at " .. Seen(button))
        end
    end
    local function Visible(message)
        for _, button in ipairs(buttons) do
            if not button.disabled then
                Check(Drawn(Visual.GetState(button).icon) == 1, message .. ": " .. button.name .. " is faded")
            end
        end
    end
    local function Set(key, value)
        local stored, reason = Skin.SetOption(key, value)
        assert(stored, key .. ": " .. tostring(reason))
        RunTimers()
    end
    local function Enter(button)
        button.hovered = true
        button.scripts.OnEnter(button)
    end
    local function Leave(button)
        button.hovered = false
        button.scripts.OnLeave(button)
    end
    local function Cover(covered)
        UIParent:SetAlpha(covered and 0 or 1)
        core.afkCoverVisible = covered
        for _, notify in pairs(core.afkCoverListeners) do notify(covered) end
    end

    local settings = NS.DB.icons.microMenu
    Check(settings.layoutMode == "owned" and settings.visibility == "always", "the factory bar changed")
    assert(Skin.Apply(MicroMenu, "fade-contract"))
    RunTimers()
    local bar = NS.OwnedMicroBar.GetFrames()
    Check(MicroMenu:GetParent() == bar, "the owned bar did not take the menu")

    -- Blizzard dims a disabled button to 0.5; the overlay paints its own disabled opacity.
    local greyed = buttons[2]
    greyed.disabled = true
    greyed:SetAlpha(0.5)
    greyed.scripts.OnDisable(greyed)
    RunTimers()

    for _, style in ipairs({ "line", "bold" }) do
        Set("iconStyle", style)
        Set("disabledOpacity", 0.8)
        Visible(style .. ", always shown")
        Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "a disabled button is not painted at its own opacity")

        Set("visibility", "mouseover")
        Hidden(style .. ", mouseover, pointer elsewhere")
        Enter(buttons[1])
        Visible(style .. ", pointer on a button")
        Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "mouseover dims a disabled button twice")
        flagWrites = 0
        Leave(buttons[1])
        Enter(buttons[3])
        Leave(buttons[3])
        Enter(bar)
        Check(flagWrites == 0, "moving along the revealed bar wrote its overlays again")
        Leave(bar)
        RunTimers()
        Hidden(style .. ", pointer left")
        flagWrites = 0
        assert(Skin.RefreshActive())
        RunTimers()
        Check(flagWrites == 0, "an unchanged refresh wrote the overlays again")

        locked = true
        Enter(buttons[1])
        Visible(style .. ", pointer on a button in combat")
        Leave(buttons[1])
        RunTimers()
        Hidden(style .. ", pointer left in combat")
        locked = false

        -- The AFK screen fades UIParent and returns to what the bar showed.
        Cover(true)
        Hidden(style .. ", AFK over a hidden bar")
        Cover(false)
        Hidden(style .. ", back from AFK with the pointer elsewhere")
        Enter(buttons[1])
        Cover(true)
        Hidden(style .. ", AFK over a revealed bar")
        Cover(false)
        Visible(style .. ", back from AFK with the pointer on the bar")
        Leave(buttons[1])
        RunTimers()

        editCallbacks["EditMode.Enter"]()
        Visible(style .. ", Edit Mode")
        editCallbacks["EditMode.Exit"]()
        Hidden(style .. ", after Edit Mode")

        Set("visibility", "always")
        Visible(style .. ", always shown again")
        Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "a disabled button stays dimmed twice")

        health = 1
        Set("loadShowWhenInjured", true)
        Hidden(style .. ", full health")
        MicroMenu:ResetMicroMenuPosition()
        RunTimers()
        Hidden(style .. ", full health, Blizzard laid its menu out again")
        for _, material in ipairs({ "midnightDark", "forever" }) do
            Set("barMaterial", material)
            Hidden(style .. ", full health, bar material " .. material)
        end
        FireHealth(0.6)
        Visible(style .. ", injured")
        Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "health gate dimmed a disabled button twice")
        flagWrites = 0
        FireHealth(0.5)
        Check(flagWrites == 0, "a health update wrote the overlays")
        Cover(true)
        Cover(false)
        FireHealth(1)
        Hidden(style .. ", healed after AFK")
        -- Combat closes Edit Mode; the bar itself is only applied again afterwards.
        editCallbacks["EditMode.Enter"]()
        Visible(style .. ", Edit Mode at full health")
        locked = true
        editCallbacks["EditMode.Exit"]()
        FireHealth(1)
        Hidden(style .. ", Edit Mode closed by combat at full health")
        locked = false
        Set("visibility", "mouseover")
        Enter(buttons[1])
        Hidden(style .. ", pointer on a button at full health")
        FireHealth(0.6)
        Visible(style .. ", pointer on a button, injured")
        Leave(buttons[1])
        RunTimers()
        Hidden(style .. ", injured, pointer elsewhere")
        Set("loadShowWhenInjured", false)
        Hidden(style .. ", health rule off, pointer elsewhere")
        Set("visibility", "always")
        Visible(style .. ", both rules off")
        Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "the health rule left a disabled button dimmed twice")
    end

    -- A button that arrives while the bar is hidden (housing unlocked later).
    Set("visibility", "mouseover")
    buttons[4] = MicroButton("HousingMicroButton", 4)
    MicroMenu.numButtons = 4
    Skin.RefreshActive()
    RunTimers()
    Hidden("a new button on a hidden bar")
    Enter(buttons[4])
    Visible("a new button on a revealed bar")
    Leave(buttons[4])
    RunTimers()

    -- In a flat look the button's own colors and the hover highlight replace each other.
    Set("visibility", "always")
    Set("hoverStyle", "softFill")
    Set("buttonBackground", true)
    local overlayState = Visual.GetState(buttons[1])
    local function Shade(key) return (overlayState[key].corner or 1) * (overlayState[key].tint or 1) end
    Enter(buttons[1])
    Check(Shade("fill") == 1 and Shade("edge") == 1, "the button's own colors darken its hover highlight")
    Leave(buttons[1])
    Check(Shade("fill") == .1 and Shade("edge") == .3, "the button kept its hover highlight")

    -- Blizzard's layout knows neither rule: the menu goes back fully visible.
    Set("layoutMode", "blizzard")
    Check(MicroMenu:GetParent() == MicroMenuContainer, "Blizzard's layout did not get the menu back")
    Visible("Blizzard's layout after a hidden bar")
    Check(Drawn(Visual.GetState(greyed).icon) == 0.8, "Blizzard's layout dims a disabled button twice")
    local overlay = Visual.GetState(greyed).icon
    Visual.HealthGate(true, 0)
    Visual.Restore(greyed)
    Visual.HealthGate(true, 0.3)
    Check(overlay.alpha == 1, "health updates still reach a retired disabled overlay")
    Visual.HealthGate(false, 1)
end

for _, forever in ipairs({ false, true }) do
    client = forever and "Forever" or "Retail"
    Run(forever)
end
print("Suite skin Micro Bar fade: " .. checks .. " checks passed")
