-- "Tooltip border color" (Units) and "Class-colored player names" on the rich unit card. The card copies Blizzard's
-- title, so its name, accent line and "title" frame are only right when it paints the finished title: the shipped
-- card, chrome, border, class color and detail files run together here, in both registration orders.
-- Blizzard's side: TooltipDataHandler.lua InternalProcessInfo (clear, lines, post-calls, Show; a rebuild of an open
-- tooltip runs no OnShow), TooltipDataRules.lua UnitName (a friendly player's name line is white).
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Strict = Support.StrictSecrets(root)
Strict.Install()
local checks = 0
local function Check(value, message) if not value then error(message, 2) end checks = checks + 1 end
local function Noop() end

local CLASS, WHITE, THEME, OWN = "1.00 0.49 0.04", "1.00 1.00 1.00", "0.10 0.20 0.30", "0.42 0.52 0.66"
local HOSTILE = "0.80 0.30 0.22"
local function Hex(color) return color and ("%.2f %.2f %.2f"):format(color[1], color[2], color[3]) or "none" end

local function Widget(kind)
    local w = { kind = kind, scripts = {}, shown = true, alpha = 1, color = { 1, 1, 1, 1 }, level = 4 }
    function w:HookScript(name, callback)
        local old = self.scripts[name]
        self.scripts[name] = old and function(...) old(...) callback(...) end or callback
    end
    function w:SetScript(name, callback) self.scripts[name] = callback end
    function w:HasScript() return true end
    function w:IsShown() return self.shown end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:SetShown(value) self.shown = value == true end
    function w:GetAlpha() return self.alpha end
    function w:SetAlpha(value) self.alpha = value end
    function w:SetText(value) self.text = value end
    function w:GetText() return self.text end
    function w:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function w:GetTextColor() return unpack(self.color) end
    function w:SetVertexColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function w:GetVertexColor() return unpack(self.color) end
    function w:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function w:GetFrameLevel() return self.level end
    function w:SetFrameLevel(value) self.level = value end
    function w:IsForbidden() return false end
    function w:IsProtected() return self.protected == true, false end
    function w:CreateTexture() return Widget("Texture") end
    function w:CreateFontString() return Widget("FontString") end
    function w:GetEffectiveScale() return 1 end
    function w:GetWidth() return 208 end
    function w:GetTop() return 1000 end
    function w:GetRight() return 1000 end
    function w:GetLeft() return 0 end
    for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "EnableMouse",
        "SetTexture", "SetGradient", "SetJustifyH", "SetMaxLines", "SetWordWrap", "SetParent", "RegisterEvent",
        "UnregisterAllEvents", "SetTexCoord", "GetPoint" }) do w[name] = Noop end
    return w
end

local function Build(cardFirst, unitTip)
    local world = { reported = {}, timers = {}, combat = false, class = "DRUID", player = true, rebuilds = 0 }
    UIParent = Widget("Frame")
    CreateFrame = function(kind) return Widget(kind) end
    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    InCombatLockdown = function() return world.combat end
    canaccesstable = function(value) return not Strict.IsSecret(value) end
    securecallfunction = Support.Dispatcher(world.reported)
    C_Timer = { After = function(_, job) world.timers[#world.timers + 1] = job end }
    Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Object = 4, UnitAura = 7, Mount = 10, PetAction = 11, Totem = 18,
        Flyout = 22, Quest = 23, Macro = 25 }, TooltipDataLineType = { UnitName = 2 } }
    RAID_CLASS_COLORS = { DRUID = { r = 1, g = .49, b = .04 } }
    FACTION_BAR_COLORS = { [2] = { r = .8, g = .3, b = .22 } }
    UnitIsPlayer = function(unit) assert(unit == "raid7") return world.player end
    UnitClass = function(unit) assert(unit == "raid7") return "Druid", world.class end
    UnitName = function() return "Leafy", "Ysera" end
    UnitReaction = function() return 2 end
    -- UnitDocumentation.lua: takes a secret GUID from addon code; the answer is secret for a unit outside the group.
    UnitTokenFromGUID = function() return world.foreign and Strict.New("string") or "raid7" end
    UnitIsUnit = function() return false end
    GetTime = function() return 100 end
    SharedTooltip_SetBackdropStyle, GameTooltip_SetDefaultAnchor = Noop, Noop
    NotifyInspect, ClearInspectPlayer = Noop, Noop
    hooksecurefunc = function(target, name, callback)
        local owner = type(target) == "table" and target or _G
        if owner == _G then name, callback = target, name end
        local before = owner[name]
        owner[name] = function(...) before(...) callback(...) end
    end
    TooltipComparisonManager = { AnchorShoppingTooltips = Noop }

    -- The tooltip under test: Blizzard's shared one, or the frame Core owns on 12.2 (MSUF_UnitGameTooltip).
    local function Tooltip(name)
        local tip = Widget("GameTooltip")
        tip.shown, tip.NineSlice = false, Widget("Frame")
        for _, piece in ipairs({ "Center", "TopEdge", "BottomEdge" }) do tip.NineSlice[piece] = Widget("Texture") end
        function tip.NineSlice:GetBorderColor() return self.TopEdge:GetVertexColor() end
        function tip.NineSlice:SetBorderColor(...) self.TopEdge:SetVertexColor(...) self.BottomEdge:SetVertexColor(...) end
        local title = Widget("FontString")
        function title:GetBottom() return 982 end
        _G[name .. "TextLeft1"], tip.title = title, title
        function tip:GetName() return name end
        function tip:GetTop() return 900 end
        function tip:GetLeftLine(index) return index == 1 and self.title or nil end
        function tip:GetPrimaryTooltipInfo() return self.info end
        function tip:GetProcessingTooltipInfo() return self.info end
        function tip:GetPrimaryTooltipData() return self.info and self.info.tooltipData end
        function tip:IsTooltipType(kind) return self.info ~= nil and self.info.tooltipData.type == kind end
        function tip:AddDoubleLine(label, value) world.lines[label] = value end
        return tip
    end
    GameTooltip, BuffFrameTooltip = Tooltip("GameTooltip"), Tooltip("BuffFrameTooltip")
    world.tip = unitTip and Tooltip("MSUF_UnitGameTooltip") or GameTooltip

    local appearance, modules, config, client = {}, {}, {}, {}
    issecretvalue = Strict.IsSecret
    assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite", appearance)
    local Safety = appearance.Safety
    local S = { Dispatch = Support.Dispatcher(world.reported), Text = function(text) return text end,
        Install = function(id, module) modules[id] = module end,
        Public = function(value) return not Strict.IsSecret(value) end, RegisterOwnedMover = Noop,
        SetFont = Noop, CreateFrame = CreateFrame, CreateTexture = function() return Widget("Texture") end,
        CreateFontString = function() return Widget("FontString") end }
    S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value ~= "" and value or nil end
    S.Finite = function(value) return S.Public(value) and type(value) == "number" and value == value end
    local suite = { UnitMount = { Read = Noop }, Finish = function(call, ...) call(...) return true end, Safety = Safety, Suite = S, Client = client, IsSecret = Strict.IsSecret, Finite = S.Finite,
        AppearancePrimitives = { Safety = Safety }, InCombat = function() return world.combat end,
        IsCombatLocked = function() return world.combat end, TooltipPositions = { sources = {}, byID = {} },
        Text = S.Text, Skin = { GetWindowShape = Noop, PaintRoundedWindowOutline = Noop },
        Shape = { Family = Noop, Size = Noop, Lean = Noop },
        PrepareIconTexture = function(texture) return texture end,
        CatalogBuild = { Module = function() return { rules = { enabled = {} } } end, Add = Noop },
        HostBridge = { UnitFrameNativeTooltip = function() return unitTip and world.tip or nil end,
            SetUnitFrameTooltipPanelStyler = function() return true end, SetUnitFrameTooltipPanelPositioner = Noop } }
    local listeners = {}
    local NS = { NS = suite, Suite = S, Safety = Safety, Client = client, SuiteCore = function() return suite end,
        IsCombatLocked = suite.IsCombatLocked, CombatGate = { RunOrDefer = Noop }, CopyValue = function(value)
            local copy = value
            if type(value) == "table" then
                copy = {}
                for key, item in pairs(value) do copy[key] = item end
            end
            return copy
        end,
        Theme = { GetColor = function(role) if role == "border" then return .1, .2, .3, 1 end return 1, 1, 1, 1 end,
            Border = function() return .1, .2, .3, 1 end,
            StyleProfile = function(profile)
                profile.theme.colors = setmetatable({}, { __index = function() return { .2, .2, .2, 1 } end })
                profile.theme.shellOpacity, profile.theme.borderOpacity = 1, 1
                return true
            end },
        LookOrder = { "cleanModern" }, LookPresets = { cleanModern = { label = "Clean" } }, LabelStyle = { Apply = Noop },
        Surface = { MediaPath = Noop, SetMediaTexture = Noop, Shape = Noop, SetVisible = Noop, PaintFill = Noop,
            Attach = function() return true end, PrepareFill = function() return {} end },
        TooltipVitals = { Refresh = Noop, Depth = function() return 0 end },
        TooltipComparisonLayout = { Update = Noop }, MarkConfigured = Noop,
        Registry = { AddListener = function(owner, callback) listeners[owner] = callback end } }
    function NS.Registry.NotifyListeners(domain) for owner, callback in pairs(listeners) do callback(owner, domain) end end
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Tooltips.lua"))("MSUF_Suite", suite)
    suite.TooltipPositions = { sources = {}, byID = {} }
    NS.Defaults = { theme = suite.TooltipAppearance.defaults }
    NS.DB = { enabled = true, theme = { itemTooltipStyle = "card", tooltipLayout = {} } }
    assert(loadfile(root .. "/MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite", NS)
    local processor = Support.TooltipFixture(root, S, suite)
    for _, file in ipairs({ "TooltipChrome", "TooltipCardSettings", "ItemTooltipCard", "ItemHeaderDrawing", "TooltipMPlusScore",
        "TooltipClassColors", "TooltipBorder", "TooltipHiddenLines", "TooltipDetailText", "TooltipUnitDetails", "TooltipDetails" }) do
        assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. file .. ".lua"))("MSUF_Suite_Tooltips", NS)
    end
    world.card, world.palette, world.layout = NS.ItemTooltipCard, NS.TooltipPalette, function() return NS.DB.theme.tooltipLayout end

    -- The outline and the header are the card's own; catch them where the card makes them.
    local parts, Create, CreateOutline = {}, NS.ItemTooltipCard.Create, NS.ItemTooltipCard.CreateOutline
    NS.ItemTooltipCard.Create = function(parent) parts[parent] = { header = Create(parent) } return parts[parent].header end
    NS.ItemTooltipCard.CreateOutline = function(parent) parts[parent].outline = CreateOutline(parent) return parts[parent].outline end
    local detailConfig = setmetatable({ borderColor = 3, titles = true, anchor = 1,
        growth = 1, fixedX = 0, fixedY = 0 }, { __index = function() return false end })
    world.details = detailConfig
    local context = { Event = Noop, After = Noop, Cancel = Noop }
    local function EnableCard()
        NS.TooltipChrome.Apply(GameTooltip, NS)
        if unitTip then NS.TooltipChrome.Apply(world.tip, NS) end
        NS.ItemTooltipCard.SetTypeStyle("unit", "custom")
        NS.ItemTooltipCard.Refresh()
    end
    local function EnableHelpers()
        for _, id in ipairs({ "tooltipClassColors", "tooltipDetails" }) do
            modules[id].active, modules[id].config, modules[id].context = true, detailConfig, context
            modules[id]:Enable()
        end
    end
    if cardFirst then EnableCard() EnableHelpers() else EnableHelpers() EnableCard() end

    function world.Frame()
        local jobs = world.timers
        world.timers = {}
        for _, job in ipairs(jobs) do job() end
    end
    function world.Process()
        local tip, secret = world.tip, world.secret
        local token = "raid7"
        if secret then token = Strict.New("string") end
        local line = { type = secret and Strict.New("number") or 2, unitToken = token, lineIndex = 1,
            leftText = secret and Strict.New("string") or "Leafy-Ysera" }
        tip.info = { getterName = world.hover and "GetWorldCursor" or "GetUnit", getterArgs = not world.hover and { "raid7" } or nil,
            tooltipData = { type = 2, guid = secret and Strict.New("string") or "Player-1-1", lines = { line } } }
        world.lines = {}
        tip.scripts.OnTooltipCleared(tip)
        tip.title.text, tip.title.color = line.leftText, world.player and { 1, 1, 1, 1 } or { .8, .3, .22, 1 }
        processor.Run(2, tip, tip.info.tooltipData)
        if not tip.shown then
            tip.shown = true
            tip.scripts.OnShow(tip)
        end
    end
    function world.Leave()
        world.tip.shown = false
        world.tip.scripts.OnHide(world.tip)
        world.Frame()
    end
    function world.Colors()
        local part = parts[world.tip]
        local outline = part.outline
        return Hex(part.header.title.color), Hex(part.header.rule.color),
            outline.frame:IsShown() and Hex(outline.edges[1].color) or "native " .. Hex(world.tip.NineSlice.TopEdge.color)
    end
    function world.Expect(label, name, border)
        Check(#world.reported == 0, label .. ": raised " .. tostring(world.reported[1]))
        local title, rule, edge = world.Colors()
        Check(title == name, label .. ": the name is " .. title .. " instead of " .. name)
        Check(rule == name, label .. ": the accent line is " .. rule .. " instead of " .. name)
        Check(edge == border, label .. ": the border is " .. edge .. " instead of " .. border)
    end
    return world
end

local FRAMES = { suite = { CLASS, THEME }, title = { CLASS, CLASS }, custom = { OWN, OWN }, native = { "native " .. CLASS, nil } }
for _, unitTip in ipairs({ false, true }) do
    for _, cardFirst in ipairs({ false, true }) do
        local world = Build(cardFirst, unitTip)
        local place = (unitTip and "Core's unit tooltip" or "GameTooltip") .. (cardFirst and ", card enabled first" or ", helpers enabled first")
        for mode, border in pairs(FRAMES) do
            for _, surface in ipairs({ "unified", "split" }) do
                for choice = 3, 1, -2 do
                    if border[choice == 3 and 1 or 2] then
                        world.combat, world.secret = false, false
                        world.details.borderColor = choice
                        world.card.Set("borderMode", mode)
                        world.card.Set("cardSurface", surface)
                        local expected = border[choice == 3 and 1 or 2]
                        for _, state in ipairs({ "world", "instanced combat" }) do
                            world.combat, world.secret = state ~= "world", state ~= "world"
                            local label = ("%s, %s, frame %s, %s, border choice %d"):format(place, state, mode, surface, choice)
                            world.Process()
                            world.Frame()
                            world.Expect(label .. ", first hover", CLASS, expected)
                            world.Process()
                            if mode ~= "native" then world.Expect(label .. ", rebuilt while open, same frame", CLASS, expected) end
                            world.Frame()
                            world.Expect(label .. ", rebuilt while open", CLASS, expected)
                            world.Leave()
                        end
                    end
                end
            end
        end
    end
end

-- The next unit without a hide in between: a creature after a player, and back. Combat starts and ends on the way.
do
    local world = Build(true)
    world.card.Set("borderMode", "title")
    world.Process()
    world.player, world.combat = false, true
    world.Process()
    world.Frame()
    world.Expect("a creature after a player", HOSTILE, HOSTILE)
    world.player, world.secret = true, true
    world.Process()
    world.Frame()
    world.Expect("a raid member after a creature", CLASS, CLASS)
    world.combat, world.secret = false, false
    world.Process()
    world.Frame()
    world.Expect("the same raid member after combat", CLASS, CLASS)
    -- A class the client keeps secret stays unread: Blizzard's own name color, no border.
    world.details.borderColor, world.class = 3, Strict.New("string")
    world.Process()
    world.Frame()
    world.Expect("a secret class", WHITE, WHITE)
end

-- A tooltip the client protects in combat: Blizzard's own art stays untouched by the chrome, the card's outline is ours.
do
    local world = Build(false)
    world.card.Set("borderMode", "suite")
    world.combat, world.secret, world.tip.protected = true, true, true
    world.Process()
    world.Frame()
    world.Expect("a protected tooltip", CLASS, CLASS)
    world.Process()
    world.Frame()
    world.Expect("a protected tooltip, rebuilt", CLASS, CLASS)
    world.combat = false
    world.card.Set("borderMode", "title")
    world.combat = true
    world.Process()
    world.Frame()
    world.Expect("a protected tooltip, frame in the title color", CLASS, CLASS)
    world.combat = false
    world.card.Set("borderMode", "suite")
    world.combat, world.details.borderColor = true, 1
    world.Process()
    world.Frame()
    world.Expect("a protected tooltip without a border color", CLASS, THEME)
    -- Nothing of the tint stays where Blizzard's own border could not be read.
    local slice = world.tip.NineSlice
    local ReadBorder = slice.GetBorderColor
    slice.GetBorderColor, world.details.borderColor = Noop, 3
    world.Process()
    world.Leave()
    slice.GetBorderColor, world.details.borderColor = ReadBorder, 1
    world.Process()
    world.Frame()
    world.Expect("the tooltip after an unreadable border", CLASS, THEME)
    -- Combat ends while it is open, then it closes: nothing stays either.
    world.details.borderColor = 3
    world.Process()
    world.combat = false
    world.Leave()
    world.details.borderColor, world.secret = 1, false
    world.Process()
    world.Frame()
    world.Expect("the next tooltip after combat", CLASS, THEME)
    Check(Hex(world.tip.NineSlice.TopEdge.color) == THEME, "Blizzard's border kept the tint: " .. Hex(world.tip.NineSlice.TopEdge.color))
end

-- Units hovered in the game world: only the GUID is left, and it can be secret as well. A raid member resolves, and the
-- other lines that ask for the unit go on with it; the answer for a foreign player is secret and stays unread.
for _, unitTip in ipairs({ false, true }) do
    local world = Build(false, unitTip)
    local config, requests = world.details, {}
    for _, key in ipairs({ "guildRank", "hideFaction", "itemLevel", "inspectHovered", "unitMount", "mythicForces" }) do config[key] = true end
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return false end, ShouldAurasBeSecret = function() return world.secret end }
    C_ChallengeMode = { IsChallengeModeActive = function() return true end }
    UnitCanAttack, UnitIsDeadOrGhost, CanInspect = function() return false end, function() return false end, function() return true end
    UnitGUID = function(unit) assert(unit == "raid7") return "Player-1-7" end
    UnitFactionGroup = function(unit) assert(unit == "raid7") return "Alliance", "Alliance" end
    GetGuildInfo = function(unit) assert(unit == "raid7") return "Guild", "Officer", 2 end
    NotifyInspect = function(unit) requests[#requests + 1] = unit end
    world.card.Set("borderMode", "title")
    world.hover = true
    for _, state in ipairs({ "world", "instanced combat" }) do
        world.combat, world.secret, world.foreign = state ~= "world", state ~= "world", false
        local label = "hover in the game world, " .. state
        local now = GetTime() + 100 -- past the quiet period of the last inspect
        requests, GetTime = {}, function() return now end
        world.Process()
        world.Frame()
        world.Expect(label, CLASS, CLASS)
        world.Process()
        world.Frame()
        world.Expect(label .. ", rebuilt", CLASS, CLASS)
        Check(world.lines["Guild rank"] == "Officer (3)", label .. ": no guild rank")
        Check(#requests == 1 and requests[1] == "raid7", label .. ": the hovered member was asked " .. #requests .. " times")
        world.Leave()
    end
    requests = {}
    world.foreign = true
    world.Process()
    world.Frame()
    world.Expect("a foreign player in the game world", WHITE, WHITE)
    Check(next(world.lines) == nil and #requests == 0, "a secret unit answer was used")
    world.Leave()
end

-- The name off the header tint keeps the look's title color, and every shipped look shows the class on the name.
do
    local world = Build(true)
    world.card.Set("borderMode", "title")
    world.card.Set("tint", false)
    world.Process()
    world.Process()
    world.Frame()
    local name, _, border = world.Colors()
    Check(name == WHITE and border == CLASS, "the header tint is off: " .. name .. " / " .. border)
    world.Leave()
    local looks = {}
    for key in pairs(world.card.Presets) do looks[#looks + 1] = key end
    for _, choice in ipairs(world.palette.choices) do looks[#looks + 1] = choice.key end
    for _, key in ipairs(looks) do
        Check(world.card.SetPreset(key, true, true), key .. " did not apply")
        if key ~= "compact" then
            world.Process()
            world.Process()
            world.Frame()
            local title, _, edge = world.Colors()
            Check(title == CLASS, key .. ": the name is " .. title)
            Check(world.layout().borderMode == "custom" or edge == CLASS, key .. ": the border is " .. edge)
            world.Leave()
        end
    end
end
print("Suite tooltip unit colors: " .. checks .. " checks passed")
