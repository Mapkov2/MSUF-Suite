-- A tooltip placed "At UI element" above or below its element keeps the whole
-- card at the chosen distance. The card is larger than the native tooltip: its
-- header reaches above the frame and the unit bars hang below it. Real anchor,
-- card and unit bars on both clients, with the unit tooltips of MSUF 8.0.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local hostTooltips = root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames/Runtime/MSUF_UnitTooltips.lua"
local checks = 0
local function Check(value, message) assert(value, message); checks = checks + 1 end
local function Noop() end
local function Yes() return true end
local function No() return false end

local RIGHT, LEFT, ABOVE, BELOW = 1, 2, 3, 4
local GAP = 12

------------------------------------------------------------------ client regions
-- Anchors resolve to edges as on the client: a frame that anchors to a moved frame moves with it.
local Region = {}
Region.__index = Region
local created

local function NewRegion(kind, parent)
    local region = setmetatable({ kind = kind, parent = parent, shown = true, points = {}, scripts = {}, children = {},
        width = 0, height = 0, level = parent and parent.level + 1 or 0, alpha = 1, color = { 1, 1, 1, 1 } }, Region)
    if parent and kind ~= "Texture" and kind ~= "FontString" then parent.children[#parent.children + 1] = region end
    created = created + 1
    return region
end

local function Spot(region, point)
    local left, bottom, right, top = region:Edges()
    local x = point:find("LEFT", 1, true) and left or point:find("RIGHT", 1, true) and right or (left + right) / 2
    local y = point:find("TOP", 1, true) and top or point:find("BOTTOM", 1, true) and bottom or (bottom + top) / 2
    return x, y
end

function Region:Edges()
    if self == UIParent then return 0, 0, 1600, 900 end
    local left, bottom, right, top, midX, midY
    for _, anchor in ipairs(self.points) do
        local point = anchor[1]
        local x, y = Spot(anchor[2], anchor[3])
        x, y = x + anchor[4], y + anchor[5]
        if point:find("LEFT", 1, true) then left = x elseif point:find("RIGHT", 1, true) then right = x else midX = x end
        if point:find("TOP", 1, true) then top = y elseif point:find("BOTTOM", 1, true) then bottom = y else midY = y end
    end
    local w, h = self.width, self.height
    left = left or right and right - w or (midX or 0) - w / 2
    bottom = bottom or top and top - h or (midY or 0) - h / 2
    return left, bottom, right or left + w, top or bottom + h
end
function Region:SetPoint(point, relative, relativePoint, x, y)
    if type(relative) == "number" then relative, x, y = nil, relative, relativePoint relativePoint = nil end
    for index, anchor in ipairs(self.points) do if anchor[1] == point then table.remove(self.points, index) break end end
    self.points[#self.points + 1] = { point, relative or self.parent or UIParent, relativePoint or point, x or 0, y or 0 }
end
function Region:ClearAllPoints() self.points = {} end
function Region:SetParent(parent)
    self.parent, self.level = parent, parent.level + 1
    parent.children[#parent.children + 1] = self
end
function Region:SetAllPoints(target)
    self.points = {}
    self:SetPoint("TOPLEFT", target or self.parent, "TOPLEFT")
    self:SetPoint("BOTTOMRIGHT", target or self.parent, "BOTTOMRIGHT")
end
function Region:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function Region:GetNumPoints() return #self.points end
function Region:GetLeft() return (self:Edges()) end
function Region:GetBottom() return (select(2, self:Edges())) end
function Region:GetRight() return (select(3, self:Edges())) end
function Region:GetTop() return (select(4, self:Edges())) end
function Region:GetWidth() local left, _, right = self:Edges() return right - left end
function Region:GetHeight() return self.height end
function Region:Run(name, ...) local script = self.scripts[name] if script then script(self, ...) end end
function Region:SetSize(width, height)
    if self.width == width and self.height == height then return end
    self.width, self.height = width, height
    self:Run("OnSizeChanged", width, height)
end
function Region:SetHeight(height) self:SetSize(self.width, height) end
function Region:SetWidth(width) self:SetSize(width, self.height) end
function Region:SetScript(name, script) self.scripts[name] = script end
function Region:HookScript(name, script)
    local before = self.scripts[name]
    self.scripts[name] = before and function(...) before(...) script(...) end or script
end
function Region:HasScript() return true end
function Region:Show() if not self.shown then self.shown = true self:Run("OnShow") end end
function Region:Hide() if self.shown then self.shown = false self:Run("OnHide") end end
function Region:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Region:IsShown() return self.shown end
function Region:GetFrameLevel() return self.level end
function Region:SetFrameLevel(level) self.level = level end
function Region:SetAlpha(alpha) self.alpha = alpha end
function Region:GetAlpha() return self.alpha end
function Region:GetEffectiveScale() return 1 end
function Region:SetText(text) self.text = text end
function Region:GetText() return self.text end
function Region:SetFormattedText(format, ...) self.text = format:format(...) end
function Region:GetStringWidth() return 40 end
function Region:GetFont() return "Fonts\\FRIZQT__.TTF", 10, "" end
function Region:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function Region:GetTextColor() return unpack(self.color) end
function Region:SetStatusBarTexture() self.fill = self.fill or NewRegion("Texture", self) end
function Region:GetStatusBarTexture() return self.fill end
function Region:SetValue(value) self.value = value end
function Region:GetValue() return self.value end
function Region:GetMinMaxValues() return 0, 1 end
function Region:CreateTexture() return NewRegion("Texture", self) end
function Region:CreateFontString() return NewRegion("FontString", self) end
function Region:IsProtected() return self.protected == true, self.protected == true end
Region.IsForbidden, Region.IsAnchoringSecret, Region.IsAnchoringRestricted = No, No, No
Region.CanBeAccessedInContext = Yes
for _, name in ipairs({ "EnableMouse", "SetFrameStrata", "SetClampedToScreen", "SetWordWrap", "SetJustifyH", "SetMaxLines",
    "SetTexture", "SetTexCoord", "SetColorTexture", "SetVertexColor", "SetDrawLayer", "SetStatusBarColor", "SetMinMaxValues",
    "SetFont", "RegisterEvent", "UnregisterEvent", "RegisterUnitEvent", "UnregisterAllEvents", "SetMovable" }) do
    Region[name] = Noop
end

------------------------------------------------------------------ client tooltip
-- GameTooltipDataMixin as addons meet it: SetOwner clears and hides, the post-calls run before Show, Show sizes the frame.
local postCalls
local function NewTooltip(name)
    local tip = NewRegion("GameTooltip", UIParent)
    tip.shown = false
    local title = NewRegion("FontString", tip)
    title:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, -10)
    title:SetSize(120, 14)
    _G[name .. "TextLeft1"] = title
    function tip:GetName() return name end
    function tip:GetLeftLine() return title end
    function tip:GetOwner() return self.owner end
    function tip:IsOwned(owner) return self.owner == owner end
    function tip:GetAnchorType() return self.anchorType, 0, 0 end
    function tip:SetAnchorType(anchor) self.anchorType = anchor end
    function tip:SetOwner(owner, anchor)
        self:Hide()
        self.data = nil
        self:Run("OnTooltipCleared")
        self.owner, self.anchorType = owner, anchor
        self:ClearAllPoints()
        if anchor == "ANCHOR_RIGHT" then self:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT") end
    end
    function tip:GetPrimaryTooltipData() return self.data end
    function tip:GetPrimaryTooltipInfo() return self.data and self.info end
    function tip:GetProcessingTooltipInfo() return self.info end
    function tip:Build(getter, argument, data)
        self.data = data
        self.info = { getterName = getter, getterArgs = { argument }, tooltipData = data }
        title:SetText(data.lines[1].leftText)
        for _, kind in ipairs({ TooltipDataProcessor.AllTypes, data.type }) do
            for _, callback in ipairs(postCalls[kind] or {}) do callback(self, data) end
        end
        self:SetSize(200, 20 + 16 * #data.lines)
        self:Show()
        return true
    end
    function tip:SetItemByID(id)
        return self:Build("GetItemByID", id, { type = Enum.TooltipDataType.Item, id = id, hyperlink = "item:" .. id,
            lines = { { type = 0, leftText = "Worn Axe" }, { type = 0, leftText = "Item Level 45" } } })
    end
    function tip:SetUnit(unit)
        return self:Build("GetUnit", unit, { type = Enum.TooltipDataType.Unit, lines = {
            { type = Enum.TooltipDataLineType.UnitName, leftText = "Wolf", unitToken = unit }, { type = 0, leftText = "Level 80" } } })
    end
    return tip
end

local function LoadClient(flavor)
    created, postCalls = 0, {}
    UIParent = NewRegion("Frame")
    Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Object = 4, UnitAura = 7, Mount = 10, PetAction = 11, Totem = 18,
        Flyout = 22, Quest = 23, Macro = 25 }, TooltipDataLineType = { UnitName = 2 } }
    TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPostCall = function(kind, callback)
        postCalls[kind] = postCalls[kind] or {}
        table.insert(postCalls[kind], callback)
    end }
    TooltipComparisonManager = { AnchorShoppingTooltips = Noop }
    CurveConstants = { ScaleTo100 = {} }
    GameTooltip, MSUF_UnitGameTooltip, MSUF_PlayerInfoFrame = nil, nil, nil
    GameTooltip = NewTooltip("GameTooltip")
    CreateFrame = function(kind, name, parent)
        if kind == "GameTooltip" then return NewTooltip(name) end
        local frame = NewRegion(kind, parent)
        if name then _G[name] = frame end
        return frame
    end
    GameTooltip_SetDefaultAnchor = function(tip, owner) tip:SetOwner(owner, "ANCHOR_NONE") end
    canaccesstable = function(value) return type(value) == "table" end
    issecretvalue = No
    securecallfunction = function(callback, ...) return callback(...) end
    hooksecurefunc = function(target, method, callback)
        if type(target) == "string" then target, method, callback = _G, target, method end
        local original = target[method]
        target[method] = function(...)
            local result = original(...)
            callback(...)
            return result
        end
    end
    C_Timer = { After = function(_, callback) callback() end }
    C_Item = { GetItemInfo = function(link) return link, nil, 3, 20, 1, "Weapon", "Axe", nil, nil, 123 end,
        GetDetailedItemLevelInfo = function() return 45 end, GetItemQualityColor = function() return .1, .4, 1 end }
    C_Secrets = { ShouldUnitIdentityBeSecret = No, ShouldAurasBeSecret = No }
    GetBuildInfo = function()
        if flavor == "Forever" then return "1.60.2", "71567", "", 16002 end
        return "12.2.0", "71569", "", 120200
    end
    GetTime, GetCursorPosition = function() return 1 end, function() return 0, 0 end
    InCombatLockdown, IsAltKeyDown, IsShiftKeyDown, IsControlKeyDown = No, No, No, No
    NotifyInspect, ClearInspectPlayer = Noop, Noop
    UnitExists, UnitIsPlayer, UnitIsUnit = Yes, No, No
    UnitName, UnitGUID = function() return "Wolf" end, function() return "Creature-0-1-1-1-55-1" end
    UnitLevel, UnitClassification, UnitCreatureType = function() return 80 end, function() return "normal" end, function() return "Beast" end
    UnitHealth, UnitHealthMax = function() return 60 end, function() return 100 end
    UnitPower, UnitPowerMax = function() return 30 end, function() return 100 end
    UnitHealthPercent = function() return 60 end
end

------------------------------------------------------------------ MSUF 8.0 and the Suite
local function LoadHost(flavor, provider)
    MSUF_DB = { general = { unitTooltipProvider = provider, unitTooltipAnchor = "EXTERNAL" } }
    MSUF_PixelLayoutRegion = function(region, method, ...)
        if method then return region[method](region, ...) end
        return region
    end
    MSUF_SetFontChecked, MSUF_EnsureDB, MSUF_RegisterAnyEditModeListener = Noop, Noop, Noop
    MSUF_NS = { Optional = function(name) return _G[name] end, Require = function(name) return assert(_G[name], name) end,
        ExportPublic = function(name, value) _G[name] = value return value end, Translate = function(text) return text end,
        Util = { IsSecret = No, InCombat = No }, Client = { IsRetail = true, TaggedSecrets = flavor == "Mainline" }, Specialization = {},
        Lifecycle = { OwnSystemFrame = function(_, frame) return frame end }, EditMode = {} }
    assert(loadfile(hostTooltips))("MidnightSimpleUnitFrames", MSUF_NS)
    local tooltips = MSUF_NS.Tooltips
    MSUF_HostAPI = { version = 1, ApplyUIScaleProfile = Noop, SetResourceStack = Noop, SetUnitFrameTooltipSetting = Noop,
        GetSharedUnitTooltipOwner = tooltips.GetSharedUnitTooltipOwner,
        GetNativeUnitFrameTooltip = function() return tooltips.NativeUnitTooltip end,
        GetUnitFrameTooltipSetting = function(key) return tooltips.GetGeneral()[key] end,
        SetUnitFrameTooltipPanelStyler = tooltips.SetPanelStyler }
    return tooltips
end

local function LoadSuite()
    local suite, reported, modules = {}, {}, {}
    assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite", suite)
    local core = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))()
    suite.Public, suite.PublicText, suite.Finite, suite.IsSecret = core.Public, core.PublicText, core.Finite, core.IsSecret
    suite.Client, suite.InCombat, suite.IsCombatLocked = core.Client, No, No
    local safety = suite.Safety
    suite.AppearancePrimitives = { Safety = safety, IsCombatLocked = No,
        Cosmetics = { Fade = function(region) region:SetAlpha(0) return true end, Restore = function(region) region:SetAlpha(1) end },
        CombatGate = { Initialize = function() return { RunOrDefer = function(_, job) job() end } end } }
    suite.Dispatch, suite.Text = Support.Dispatcher(reported), function(text) return text end
    suite.CopyValue = function(value)
        if type(value) ~= "table" then return value end
        local copy = {}
        for key, field in pairs(value) do copy[key] = field end
        return copy
    end
    suite.PrepareIconTexture = function(texture) return texture end
    suite.Skin = { GetWindowShape = Noop, TooltipAppearanceChanged = Noop }
    suite.Shape = { Family = function() return "square" end, Size = No, Lean = No }
    suite.ShapeArt = { BarMaterial = Noop, ShapeBar = Noop }
    suite.ResolveTexture = function(_, fallback) return fallback end
    suite.ResolveFont = Noop
    Support.LoadTooltipPositions(root, suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeTooltip.lua"))("MSUF_Suite", suite)
    local S = { Public = suite.Public, PublicText = suite.PublicText, Finite = suite.Finite, Text = suite.Text,
        Dispatch = suite.Dispatch, Install = function(id, module) modules[id] = module end, SetFont = Noop,
        CreateFrame = function(kind, name, parent) return CreateFrame(kind, name, parent) end,
        CreateTexture = function(parent) return parent:CreateTexture() end,
        CreateFontString = function(parent) return parent:CreateFontString() end }
    suite.Suite = S
    assert(loadfile(root .. "/MSUF_Suite_Modules/TooltipLines.lua"))("MSUF_Suite_Modules", { NS = suite, Suite = S })
    MSUFSuite = suite
    local P = { DB = { enabled = true, theme = {} }, MarkConfigured = Noop, LabelStyle = { Apply = Noop },
        Theme = { GetColor = function() return 1, 1, 1, 1 end },
        Surface = { Attach = Noop, SetVisible = Noop, Shape = Noop, MediaPath = Noop, SetMediaTexture = Noop, RefreshMedia = Noop,
            RefreshAll = Noop } }
    for _, file in ipairs({ "Bootstrap", "TooltipChrome", "TooltipCardSettings", "UnitTooltipVitals", "TooltipComparisonLayout",
        "ItemTooltipCard", "ItemHeaderDrawing", "TooltipBorder", "TooltipHiddenLines", "TooltipDetailText", "TooltipUnitDetails",
        "TooltipDetails" }) do
        assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. file .. ".lua"))("MSUF_Suite_Tooltips", P)
    end
    local details = modules.tooltipDetails
    details.active, details.context = true, { Event = Noop, RemoveEvent = Noop, Cancel = Noop }
    details.config = { anchor = 1, growth = 1, fixedX = -24, fixedY = 24, cursorX = 0, cursorY = 0, cursorPoint = 2, creatureContentOrder = "" }
    for _, source in ipairs(suite.TooltipPositions.sources) do
        local config = details.config
        config[source.mode], config[source.x], config[source.y] = 1, GAP, GAP
        config[source.direction], config[source.side], config[source.point] = 1, RIGHT, 2
    end
    details:Enable()
    return P.ItemTooltipCard, details, reported
end

------------------------------------------------------------------ measuring
-- The outermost edges of a tooltip with the card parts and bars the Suite adds to it.
local function CardEdges(tip)
    local left, bottom, right, top = tip:Edges()
    for _, child in ipairs(tip.children) do
        if child.shown and #child.points > 0 then
            local _, low, _, high = child:Edges()
            bottom, top = math.min(bottom, low), math.max(top, high)
        end
    end
    return left, bottom, right, top
end

local function Gap(tip, element, side)
    local left, bottom, right, top = CardEdges(tip)
    local elementLeft, elementBottom, elementRight, elementTop = element:Edges()
    if side == ABOVE then return bottom - elementTop elseif side == BELOW then return elementBottom - top end
    if side == LEFT then return elementLeft - right end
    return left - elementRight
end

local SIDES = { [RIGHT] = "right of", [LEFT] = "left of", [ABOVE] = "above", [BELOW] = "below" }
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    for _, provider in ipairs({ "GAME", "MSUF" }) do
        LoadClient(flavor)
        local host = LoadHost(flavor, provider)
        local Card, details, reported = LoadSuite()
        local button, unitFrame = NewRegion("Button", UIParent), NewRegion("Button", UIParent)
        button:SetSize(36, 36)
        button:SetPoint("CENTER", UIParent, "CENTER")
        unitFrame:SetSize(200, 40)
        unitFrame:SetPoint("CENTER", UIParent, "CENTER")
        local label

        local function At(side)
            local config = details.config
            config.uiElementAnchor, config.unitFrameAnchor, config.uiElementSide, config.unitFrameSide = 5, 5, side, side
            details:Refresh()
        end
        local function Expect(tip, element, side, what)
            local _, relative = tip:GetPoint(1)
            Check(tip:IsShown() and relative == element, label .. what .. " is not at the hovered element")
            local gap = Gap(tip, element, side)
            Check(math.abs(gap - GAP) < .01, ("%s%s starts %.1f %s the hovered element instead of %d"):format(label, what, gap,
                SIDES[side], GAP))
            Check(#reported == 0, reported[1])
        end
        local function HoverButton()
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(1)
            return GameTooltip
        end
        local function HoverUnit()
            host.ShowUnit(unitFrame, "target")
            return provider == "MSUF" and MSUF_PlayerInfoFrame or host.NativeUnitTooltip or GameTooltip
        end

        for _, look in ipairs({ "compact", "detailed" }) do
            for _, bars in ipairs({ false, true }) do
                label = ("%s, %s unit tooltip, look %s%s: "):format(flavor, provider, look, bars and ", own bars" or "")
                assert(Card.SetPreset(look, true, true))
                Card.Set("unitHealth", bars and "show" or "native")
                Card.Set("unitPower", bars)
                for side = RIGHT, BELOW do
                    At(side)
                    local tip = HoverButton()
                    if look == "detailed" then
                        Check(select(4, CardEdges(tip)) > tip:GetTop(), label .. "the item card has no header above the tooltip")
                    end
                    Expect(tip, button, side, "the item card")
                    tip:SetItemByID(1)
                    Expect(tip, button, side, "the rebuilt item card")
                    tip:Hide()
                    tip = HoverUnit()
                    if bars then
                        Check(select(2, CardEdges(tip)) < tip:GetBottom(), label .. "the unit bars do not hang below the tooltip")
                    end
                    Expect(tip, unitFrame, side, "the unit card")
                    host.HideUnit(unitFrame)
                end
            end
        end

        if provider == "GAME" then
            label = flavor .. ", native unit tooltip: "
            At(RIGHT)
            MSUF_DB.general.unitTooltipAnchor = "EXTERNAL"
            if not host.NativeUnitTooltip then
                local defaultAnchor = GameTooltip_SetDefaultAnchor
                GameTooltip_SetDefaultAnchor = function(t, frame)
                    defaultAnchor(t, frame)
                    t:SetOwner(UIParent, "ANCHOR_NONE")
                end
                local tip = HoverUnit()
                Check(tip:GetOwner() == UIParent, label .. "the external anchor was not applied")
                Expect(tip, unitFrame, RIGHT, "externally anchored unit")
                host.HideUnit(unitFrame)
                Check(not tip:IsShown(), label .. "external tooltip survived leave")
                GameTooltip_SetDefaultAnchor = defaultAnchor
            end
            for _, anchor in ipairs({ "CURSOR", "FIXED" }) do
                MSUF_DB.general.unitTooltipAnchor = anchor
                local tip = HoverUnit()
                Expect(tip, unitFrame, RIGHT, anchor)
                Check(tip:GetOwner() == (host.NativeUnitTooltip and UIParent or unitFrame), label .. "wrong native owner")
                host.HideUnit(unitFrame)
                if tip == GameTooltip then
                    -- Another addon calls SetOwner during the first build, before Show can trigger a later OnHide.
                    local callbacks = postCalls[TooltipDataProcessor.AllTypes]
                    local function TakeOver(t)
                        table.remove(callbacks, 1)
                        t:SetOwner(UIParent, "ANCHOR_NONE")
                        t:SetPoint("TOP", UIParent, "TOP", 0, -9)
                        t:SetUnit("target")
                    end
                    GameTooltipDefaultContainer = NewRegion("Frame", UIParent)
                    GameTooltipDefaultContainer:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -9, 85)
                    for _, scoped in ipairs({ true, false }) do
                        details.config.unitFrameAnchor, details.config.uiElementAnchor = scoped and 5 or 1, scoped and 5 or 1
                        details:Refresh()
                        table.insert(callbacks, 1, TakeOver)
                        HoverUnit()
                        local point, parent, _, _, y = tip:GetPoint(1)
                        Check(point == "TOP" and parent == UIParent and y == -9, label .. "moved a new owner's tooltip")
                        host.HideUnit(unitFrame)
                        Check(tip:IsShown(), label .. "closed a new owner's tooltip")
                        tip:Hide()
                    end
                    GameTooltipDefaultContainer = nil
                    At(RIGHT)
                end
            end
            MSUF_DB.general.unitTooltipAnchor = "EXTERNAL"
        end

        -- Bars that change while the tooltip is open keep the distance; a steady tooltip is not anchored again.
        label = flavor .. ", " .. provider .. " unit tooltip: "
        At(ABOVE)
        local tip = HoverUnit()
        Card.Set("unitPowerHeight", 24)
        Expect(tip, unitFrame, ABOVE, "the card with a higher resource bar")
        Card.Set("unitPower", false)
        Expect(tip, unitFrame, ABOVE, "the card without its resource bar")
        host.HideUnit(unitFrame)
        At(BELOW)
        tip = HoverButton()
        local writes, SetPoint = 0, Region.SetPoint
        tip.SetPoint = function(...) writes = writes + 1 return SetPoint(...) end
        for _ = 1, 5 do tip:SetItemByID(1) end
        Check(writes == 0, label .. "an unchanged rebuild anchored the tooltip again")
        Expect(tip, button, BELOW, "the item card after rebuilds")

        -- An element the tooltip may not follow sends it to the default position, and later card changes leave it there.
        GameTooltipDefaultContainer = NewRegion("Frame", UIParent)
        GameTooltipDefaultContainer:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -9, 85)
        button.IsAnchoringRestricted = Yes
        tip:SetItemByID(1)
        local _, relative = tip:GetPoint(1)
        Check(relative == GameTooltipDefaultContainer, label .. "a restricted element kept its tooltip")
        assert(Card.SetPreset("dense", true, true))
        local point, container, _, x, y = tip:GetPoint(1)
        Check(point == "BOTTOMRIGHT" and container == GameTooltipDefaultContainer and x == 0 and y == 0,
            label .. "a new look pulled the tooltip back to the restricted element")
        Check(#reported == 0, reported[1])
        GameTooltipDefaultContainer = nil
    end
end
print("Suite tooltip element side: " .. checks .. " checks passed")
