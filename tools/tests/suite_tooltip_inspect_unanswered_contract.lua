-- A hidden Inspect window can still open on INSPECT_READY. Its unit can change between
-- an automatic request and the answer. Keep cached lines available during this time.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local OpenInspect = dofile(root .. "/tools/tests/inspect_window.lua")
local checks = 0

local function Run(forever)
    local client = forever and "Forever: " or "Retail: "
    local function Check(value, message) assert(value, client .. message) checks = checks + 1 end
    local reported, modules, events = {}, {}, {}
    local secret = setmetatable({}, { __tostring = function() return "<secret>" end })
    local S = { Text = function(value) return value end, Dispatch = Support.Dispatcher(reported),
        Public = function(value) return value ~= secret end, Install = function(id, module) modules[id] = module end }
    S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value ~= "" and value or nil end
    S.Finite = function(value) return S.Public(value) and type(value) == "number" and value == value end
    local NS = { Client = { isForever = forever, modernEquipment = true }, Dispatch = S.Dispatch,
        Safety = { IsForbidden = function() return false end }, IsCombatLocked = function() return false end,
        Finish = function(callback, ...) return true, callback(...) end }

    -- Only the Edit Mode sample is drawn; nothing here looks at it.
    local function Blank() return setmetatable({}, { __index = function() return function() end end }) end
    S.CreateFrame, S.CreateTexture, S.CreateFontString, S.SetFont = Blank, Blank, Blank, function() end

    -- The client: units by GUID, one GameTooltip and hooks that wrap a global.
    local clock = Support.Clock(5000)
    local units = { player = "Player-Me" }
    UnitGUID = function(unit) return units[unit] end
    UnitIsUnit = function(a, b) return units[a] ~= nil and units[a] == units[b] end
    UnitIsPlayer, UnitIsDeadOrGhost = function() return true end, function() return false end
    UnitName, UnitSex, UnitExists = function() return "Name" end, function() return 2 end, function() return false end
    C_Secrets = { ShouldUnitIdentityBeSecret = function(unit) return units[unit] == secret end }
    Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Mount = 10 }, TooltipDataLineType = { UnitName = 2 } }
    hooksecurefunc = function(name, callback)
        local original = _G[name]
        _G[name] = function(...) original(...) callback(...) end
    end
    UIParent, GameTooltip_SetDefaultAnchor, PlayerSpellsFrame = {}, function() end, nil
    local tooltip = { shown = false, lines = {}, scripts = {} }
    function tooltip:AddDoubleLine(left, right) self.lines[left] = right end
    function tooltip:IsShown() return self.shown end
    function tooltip:Show() self.shown = true end
    function tooltip:Hide() self.shown = false self.scripts.OnHide(self) end
    function tooltip:HasScript() return true end
    function tooltip:HookScript(name, callback) self.scripts[name] = callback end
    function tooltip:GetPrimaryTooltipData() return { type = Enum.TooltipDataType.Unit } end
    function tooltip:GetLeftLine() end
    GameTooltip = tooltip
    local window, server = OpenInspect(function() return forever end, function(guid) events.INSPECT_READY(modules.tooltipDetails, "INSPECT_READY", guid) end)
    local function Inspected(value) return function(unit) return server.data and server.data == units[unit] and value or 0 end end
    C_PaperDollInfo = { GetInspectItemLevel = Inspected(620) }
    C_SpecializationInfo = { GetInspectSpecialization = Inspected(62) }
    GetSpecializationInfoByID = function(id) return id, "Arcane" end

    local fixture = Support.TooltipFixture(root, S, NS)
    Support.LoadTooltipPositions(root, NS)
    local private = { NS = NS, Suite = S, TooltipChrome = { TintEdge = function() return false end } }
    for _, file in ipairs({ "TooltipBorder", "TooltipHiddenLines", "TooltipDetailText", "TooltipUnitDetails",
        "TooltipComparisonLayout", "TooltipDetails" }) do
        assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. file .. ".lua"))("MSUF_Suite_Tooltips", private)
    end
    local module = modules.tooltipDetails
    module.active = true
    module.config = { itemLevel = true, spec = true, inspectHovered = true, titles = true, anchor = 1, growth = 1, fixedX = 0, fixedY = 0 }
    module.context = Support.ModuleTimers(root, S, NS)("tooltipDetails", module, {
        Event = function(_, event, callback) events[event] = callback end })
    module:Enable()

    -- Hovers a player for some seconds; the client builds the open tooltip again every half second. A click on him
    -- can make him the target even after the hover has lasted several seconds.
    local function Hover(guid, seconds, click)
        units.mouseover = guid
        local before = #server.requests
        repeat
            tooltip.lines = {}
            local line = { type = Enum.TooltipDataLineType.UnitName, unitToken = "mouseover", leftText = "Name" }
            fixture.Run(Enum.TooltipDataType.Unit, tooltip, { type = Enum.TooltipDataType.Unit, lines = { line } })
            tooltip:Show()
            if click and seconds <= click then
                clock.Advance(.1)
                units.target, click = guid, nil
            end
            clock.Advance(math.min(.5, seconds))
            seconds = seconds - .5
        until seconds <= 0
        local level, spec = tooltip.lines["Item level"], tooltip.lines.Specialization
        tooltip:Hide()
        units.mouseover = nil
        return level == "620" and spec == "Arcane", #server.requests - before
    end
    -- /inspect, and the next target is chosen before the answer.
    local function MissedInspect(first, second)
        units.target = first
        InspectUnit("target")
        clock.Advance(.1)
        units.target = second
        clock.Advance(1)
        Check(not window.shown and window.unit == "target", "the client model opened its window for another player")
    end

    clock.Advance(6)
    local shown, asked = Hover("Player-A", 1)
    Check(shown and asked == 1, "a hovered player was not inspected")
    units.target = "Player-T"
    clock.Advance(6)
    InspectUnit("target")
    clock.Advance(1)
    Check(window.shown, "/inspect did not open the native window")
    shown, asked = Hover("Player-B", 8)
    Check(asked == 0, "a hover asked while the Inspect window was open")
    window:Close()
    clock.Advance(6)

    -- The window's answer can still come: no request of our own until it is overdue. A known level needs none.
    MissedInspect("Player-T", "Player-T2")
    shown, asked = Hover("Player-A", 1)
    Check(shown and asked == 0, "an unanswered /inspect hid a level that was already known")
    shown, asked = Hover("Player-B", 6)
    Check(asked == 0, "a hover took the inspect buffer while the native answer could still come")
    clock.Advance(600)
    -- Select a different player 1.1 s into the hover. A delayed request at 1 s would
    -- still be in flight, and the answer at 1.2 s would open the window unasked.
    shown, asked = Hover("Player-D", 8, 7)
    Check(not window.shown and asked == 0, "a late click let a hover open Blizzard's Inspect window")
    shown, asked = Hover("Player-E", 8, 8)
    Check(not window.shown and asked == 0, "an immediate click let a hover open Blizzard's Inspect window")
    units.target = secret
    shown, asked = Hover("Player-E", 8)
    Check(asked == 0, "a target with a restricted identity was taken for another player")
    units.target = nil
    shown, asked = Hover("Player-E", 3)
    Check(asked == 0 and window.unit == "target", "an empty target can acquire a player before the answer")

    -- The next answered /inspect works as ever and leaves nothing behind.
    units.target = "Player-T3"
    clock.Advance(6)
    server.answers = 7
    InspectUnit("target")
    shown, asked = Hover("Player-F", 14)
    Check(asked == 0 and window.shown, "a hover interrupted a slow native inspect")
    window:Close()
    server.answers = .2
    clock.Advance(6)
    shown, asked = Hover("Player-F", 1)
    Check(shown and asked == 1, "hovers did not ask after the window was closed")

    -- The server drops the answer; the window still owns the token.
    clock.Advance(6)
    server.answers = nil
    InspectUnit("target")
    server.answers = .2
    shown, asked = Hover("Player-G", 14)
    Check(not window.shown and asked == 0, "a lost answer was mistaken for a closed window")
    Check(#reported == 0, "a callback raised: " .. tostring(reported[1]))
end
Run(false)
Run(true)
print("Tooltip inspects after an unanswered native Inspect: passed " .. checks .. " checks on Retail and Forever")
