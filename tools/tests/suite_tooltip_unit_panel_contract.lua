-- MSUF's own unit tooltip (unit frame provider "MSUF", MSUF_PlayerInfoFrame in
-- MSUF_UnitTooltips.lua) is a plain panel that no TooltipDataProcessor
-- post-call reaches. The host bridge reports each unit it shows there; the
-- Suite's Unit callbacks then add their rows below the panel's five lines,
-- the panel grows to fit, and both panel observers (lines, vitals) run.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Strict = Support.StrictSecrets(root)
local checks = 0
local function Check(value, message) assert(value, message) checks = checks + 1 end
local function Noop() end

local function Region(parent)
    local r = { parent = parent, shown = true, color = { 1, 1, 1, 1 }, points = {}, regions = {}, children = {} }
    function r:SetText(value) self.text = value end
    function r:SetFormattedText(format, value) self.text = Strict.IsSecret(value) and value or format:format(value) end
    function r:GetText() return self.text end
    function r:SetTextColor(red, green, blue, alpha) self.color = { red, green, blue, alpha or 1 } end
    function r:GetTextColor() return unpack(self.color) end
    function r:GetFont() return "Fonts\\FRIZQT__.TTF", 10, "" end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:ClearAllPoints() self.points = {} end
    function r:Show() self.shown = true end
    function r:IsShown() return self.shown end
    function r:Hide() self.shown = false end
    function r:SetWidth(value) self.boxWidth = value end
    function r:GetStringWidth() return #(self.text or "") * 5 end
    r.SetWordWrap, r.SetJustifyH, r.SetAlpha = Noop, Noop, Noop
    return r
end

local function Frame(parent)
    local f = Region(parent)
    f.scripts = {}
    if parent then parent.children[#parent.children + 1] = f end
    function f:CreateFontString()
        local text = Region(self)
        self.regions[#self.regions + 1] = text
        return text
    end
    function f:HookScript(name, callback)
        local old = self.scripts[name]
        self.scripts[name] = function(...) if old then old(...) end callback(...) end
    end
    function f:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function f:SetParent(value) self.parent = value end
    function f:SetHeight(value) self.height = value end
    function f:GetHeight() return self.height end
    function f:GetWidth() return self.width end
    f.SetAllPoints = Noop
    return f
end
CreateFrame = function(_, _, parent) return Frame(parent) end

-- The host: its panel, settings and hover entry point.
local panel = Frame()
panel.width, panel.height = 260, 90
for _, key in ipairs({ "name", "line2", "line3", "line4", "line5" }) do panel[key] = panel:CreateFontString() end
MSUF_PlayerInfoFrame = panel
local settings = { unitTooltipProvider = "MSUF", unitTooltipMode = "ALWAYS" }
MSUF_HostAPI = { version = 1, ApplyUIScaleProfile = Noop, SetResourceStack = Noop, SetUnitFrameTooltipSetting = Noop,
    GetUnitFrameTooltipSetting = function(key) return settings[key] end }
local units = {
    party1 = { name = "Mageko", player = true, class = "MAGE", guid = "Player-1-0001", score = 2450 },
    target = { name = "Training Dummy", player = false, guid = "Creature-0-1-2-3-31146-0001" },
}
MSUF_NS = { Tooltips = { ShowUnit = function(_, unit)
    local u = units[unit]
    panel.name:SetText(u.name)
    panel.line2:SetText("Level 80")
    panel.line5:SetText("Stormwind City")
    panel:Show()
    return true
end } }
hooksecurefunc = function(api, method, callback)
    local before = api[method]
    api[method] = function(...)
        local result = before(...)
        callback(...)
        return result
    end
end
canaccesstable = function() return true end
UnitExists = function(unit) return units[unit] ~= nil end
UnitIsPlayer = function(unit) return units[unit].player end
UnitClass = function(unit) return "Mage", units[unit].class end
UnitGUID = function(unit) return units[unit].guid end
C_PlayerInfo = { GetPlayerMythicPlusRatingSummary = function(unit) return { currentSeasonScore = units[unit].score or 0 } end }
RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92 } }
DUNGEON_SCORE = "Mythic+ Rating"
local alt = false
IsAltKeyDown, IsShiftKeyDown, IsControlKeyDown = function() return alt end, function() return false end, function() return false end
Enum = { TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Quest = 3, Currency = 5, UnitAura = 7 },
    TooltipDataLineType = { UnitName = 2 } }
strsplit = function(separator, text)
    local parts = {}
    for part in (text .. separator):gmatch("(.-)%" .. separator) do parts[#parts + 1] = part end
    return unpack(parts)
end

-- The Suite: host bridge, shared tooltip lines and three unit line modules.
local reported, modules, combat = {}, {}, false
local S = { Dispatch = Support.Dispatcher(reported), Text = function(value) return value end,
    InCombat = function() return combat end, Install = function(id, m) modules[id] = m end }
S.Public = function(value) return not Strict.IsSecret(value) end
S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value ~= "" and value or nil end
S.Finite = function(value) return S.Public(value) and type(value) == "number" and value == value end
local bridgeSuite = { Public = S.Public, PublicText = S.PublicText, InCombat = S.InCombat, Dispatch = S.Dispatch }
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", bridgeSuite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeTooltip.lua"))("MSUF_Suite", bridgeSuite)
local protected = false
local ns = { HostBridge = bridgeSuite.HostBridge, IsSecret = Strict.IsSecret,
    IsCombatLocked = function() return combat end, Safety = { IsForbidden = function() return false end },
    AppearancePrimitives = { Safety = { ReadColor = function(target, name) return target[name](target) end,
        CanCreateRegions = function(_, allowImplicit) return not protected or allowImplicit == true end } } }
Support.TooltipFixture(root, S, ns)
local P = { NS = ns, Suite = S, Safety = { IsForbidden = function() return false end,
    CanCreateRegions = function() return true end,
    CreateChildFrame = function(kind, parent) return CreateFrame(kind, nil, parent) end } }
for _, file in ipairs({ "TooltipDetailText.lua", "TooltipClassColors.lua", "TooltipMPlusScore.lua", "TooltipIDs.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. file))("MSUF_Suite_Tooltips", P)
end
local vitals = 0
Check(bridgeSuite.HostBridge.SetUnitFrameTooltipPanelObserver(function() vitals = vitals + 1 end),
    "the vitals bars could not observe the panel")
for _, id in ipairs({ "tooltipClassColors", "tooltipMPlusScore" }) do
    modules[id].active = true
    modules[id]:Enable()
end
-- Creature IDs on the Alt key (Tooltip IDs' default), pressed before or after the hover.
local events = {}
local ids = modules.tooltipIDs
ids.active, ids.config = true, { idModifier = 1 }
ids.context = { Event = function(_, event, callback) events[event] = callback end,
    RemoveEvent = function(_, event) events[event] = nil end }
ids:Enable()
-- A detail whose value the client keeps secret, the way Tooltip details paints a unit's target.
local secretTarget = Strict.New("string")
local Text = P.TooltipDetailText
local detail = { active = true }
S.TooltipLines.Add(detail, "Unit", function(tip, data)
    Text.Clear(tip)
    if S.TooltipLines.UnitName(data) == "party1" then Text.Line(tip, "Target", secretTarget) end
end)

local function Hover(unit) MSUF_NS.Tooltips.ShowUnit(UIParent, unit) end
local function Rows()
    local view = panel.children[1]
    local rows = {}
    if not view then return rows, view end
    for i = 1, #view.regions, 2 do
        local left, right = view.regions[i], view.regions[i + 1]
        if left.shown then rows[#rows + 1] = { left = left, right = right } end
    end
    return rows, view
end

Hover("party1")
local rows, view = Rows()
Check(#reported == 0, "a panel line callback raised: " .. tostring(reported[1]))
Check(#rows == 2, "the MSUF panel got " .. #rows .. " Suite rows instead of the score and the target")
Check(rows[1].left.text == "Mythic+ season score" and rows[1].right.text == "2450",
    "the Mythic+ score did not reach the MSUF panel")
Check(rows[1].left.points[1][2] == panel.line5, "the first Suite row does not continue below the panel's last line")
Check(rows[1].right.boxWidth == 244 - 20 * 5 - 8, "a Suite value can run past its label and out of the panel")
Check(panel.height == 90 + 2 * 12, "the panel did not grow to fit its Suite rows: " .. tostring(panel.height))
local r, g, b = panel.name:GetTextColor()
Check(r == .25 and g == .78 and b == .92, "the player name on the MSUF panel is not class-colored")
local overlay = view.children[1] and view.children[1].regions[1]
Check(overlay and overlay.text == secretTarget and overlay.shown and overlay.points[1][2] == rows[2].right,
    "the secret target did not reach the MSUF panel through an overlay")
Check(not Strict.IsSecret(rows[2].right.text), "a secret value entered the panel's own row text")
Check(vitals == 1, "the vitals observer stopped running once the lines observe the panel")

-- The next unit, shown without a hide in between, starts from the host's panel.
Hover("target")
rows = Rows()
Check(#rows == 0 and panel.height == 90, "rows of the previous unit stayed on the MSUF panel")
r, g, b = panel.name:GetTextColor()
Check(r == 1 and g == 1 and b == 1, "the previous unit's class color stayed on the name")
Check(vitals == 2, "the vitals observer missed a unit")
alt = true
events.MODIFIER_STATE_CHANGED(ids, "MODIFIER_STATE_CHANGED", "LALT", 1)
alt = false
rows = Rows()
Check(#rows == 1 and rows[1].left.text == "Creature ID" and rows[1].right.text == "31146" and panel.height == 102,
    "Alt pressed over the MSUF panel did not add the creature ID")

-- Lines work in combat too: they read only what the client makes public.
combat = true
Hover("party1")
rows = Rows()
Check(#rows == 2 and panel.height == 114, "the MSUF panel lost its Suite rows in combat")
-- A panel that combat protects (something secure anchored to it): the Suite
-- hides only its own rows and leaves the panel's size to the host.
protected = true
Hover("target")
rows, view = Rows()
Check(#rows == 0 and panel.height == 114 and not view.shown, "the Suite wrote to a protected MSUF panel in combat")
protected, combat = false, false
Hover("target")
Check(#Rows() == 0 and panel.height == 90, "the panel kept the height of rows dropped in combat")

-- Hiding returns the panel to the host's size and drops the rows.
panel:Hide()
rows, view = Rows()
Check(#rows == 0 and panel.height == 90 and not view.shown, "a hidden MSUF panel kept its Suite rows")

-- The Blizzard provider never reaches the panel; off modules add nothing.
settings.unitTooltipProvider = "GAME"
Hover("party1")
Check(#Rows() == 0 and vitals == 5, "the panel got Suite rows while the Blizzard tooltip is the provider")
settings.unitTooltipProvider = "MSUF"
panel:Hide()

-- MSUF's own choice decides when a hover counts as shown: { out of combat, in combat, in combat with the key held }.
settings.unitTooltipModifier = "ALT"
for mode, want in pairs({ ALWAYS = { true, true, true }, OOC = { true, false, false }, COMBAT_MODIFIER = { true, false, true },
    MODIFIER = { false, false, true }, NEVER = { false, false, false } }) do
    settings.unitTooltipMode = mode
    for index, shown in ipairs(want) do
        combat, alt = index > 1, index == 3
        local before = vitals
        Hover("party1")
        Check((vitals > before) == shown, mode .. ": wrong Suite rows in case " .. index)
        panel:Hide()
    end
end
combat, alt, settings.unitTooltipMode = false, false, "ALWAYS"

modules.tooltipMPlusScore.active = false
Hover("party1")
rows = Rows()
Check(#rows == 1 and rows[1].left.text == "Target", "an off module still wrote to the MSUF panel")

local before, reads, guid = vitals, 0, UnitGUID
UnitGUID = function(unit) reads = reads + 1 return guid(unit) end
detail.active, ids.active, modules.tooltipClassColors.active = false, false, false
Hover("target")
Check(reads == 0 and not view.shown and #Rows() == 0 and panel.height == 90, "idle panel still collected unit data")
Check(vitals == before + 1, "disabling the line helpers also stopped vitals")
detail.active = true
Hover("party1")
Check(reads == 1 and #Rows() == 1 and view.shown, "the once-registered detail helper missed its next hover")
UnitGUID = guid

-- MSUF draws faction and PvP in one line ("Horde  PvP"). Each hide switch takes its own part out of it, and Unit
-- faction finds the faction there instead of adding a second one. The line comes from the host's own builder.
do
    local file = assert(io.open(root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames/Runtime/MSUF_UnitTooltips.lua"))
    local body = assert(file:read("*a"):gsub("\r", ""):match("(local function MSUF_UnitInfo_BuildLine4.-\nend)\n"))
    file:close()
    local HostLine = assert(loadstring("local function Tr(text) return text end\n" .. body .. "\nreturn MSUF_UnitInfo_BuildLine4"))()
    PVP = "PvP"
    UnitFactionGroup = function() return "Horde", "Horde" end
    GetGuildInfo = Noop
    for _, name in ipairs({ "TooltipHiddenLines.lua", "TooltipUnitDetails.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_Tooltips/" .. name))("MSUF_Suite_Tooltips", P)
    end
    detail.active = false
    local config
    S.TooltipLines.Add({ active = true }, "Unit", function(tip, data)
        S.TooltipHiddenLines.Lines(tip, data, "party1", config)
        P.TooltipUnitDetails.Paint(tip, data, "party1", config, {})
    end)
    local function Line(flagged, wanted, expected, added)
        config = wanted
        panel.line4:SetText(HostLine("Horde", flagged))
        Hover("party1")
        local shown, extra = panel.line4:GetText(), {}
        for _, row in ipairs((Rows())) do extra[#extra + 1] = row.left.text .. " " .. row.right.text end
        Check(shown == expected and table.concat(extra, ", ") == (added or ""),
            ("flagged %s: the panel shows %q and adds %q, expected %q"):format(tostring(flagged), shown,
                table.concat(extra, ", "), expected))
    end
    Line(true, {}, "Horde  PvP")
    Line(true, { hideFaction = true }, "PvP")
    Line(true, { hidePvP = true }, "Horde")
    Line(true, { hideFaction = true, hidePvP = true }, "")
    Line(true, { hideGuild = true }, "Horde  PvP")
    Line(true, { unitFaction = true }, "Horde  PvP")
    Line(true, { unitFaction = true, hidePvP = true }, "Horde")
    Line(false, { hideFaction = true }, "")
    Line(false, { hidePvP = true }, "Horde")
    Line(false, { unitFaction = true }, "Horde")
end
print("Suite tooltip unit panel: " .. checks .. " checks passed")
