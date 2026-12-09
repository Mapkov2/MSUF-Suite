local _, P = ...
local NS, S = P.NS, P.Suite

-- One TooltipDataProcessor post-call per tooltip type, shared by every Suite
-- helper that adds to Blizzard's tooltips, with one eligibility check and
-- one line style. Helpers add lines or recolor the name line after Blizzard
-- built the tooltip and before it is sized and shown. They never ask the
-- tooltip to rebuild: RefreshDataNextUpdate writes GameTooltip's update
-- fields from addon code (GameTooltip.lua). They never register line
-- pre-calls either: with one in place Blizzard packs every line of every
-- tooltip through a forbidden attribute delegate, and a registration cannot be
-- removed (TooltipDataHandler.lua). Lines that become due while a tooltip is
-- open (a modifier pressed, data arriving) join it through Lines.Open and
-- Lines.Grow instead of a rebuild.
local Lines = {}
S.TooltipLines = Lines
local LABEL_R, LABEL_G, LABEL_B = .65, .81, .87
local VALUE_R, VALUE_G, VALUE_B = 1, .88, .58
local callbacks = {}
local positioner, positionedList

function Lines.NativeUnitTooltip()
    local bridge = NS.HostBridge
    return bridge and bridge.UnitFrameNativeTooltip and bridge.UnitFrameNativeTooltip()
end

local function Run(list, kind, tooltip, data)
    if not NS.Safety.CanAccessFrame(tooltip) then return end
    local main = tooltip == GameTooltip
    local native = not main and (kind == "Unit" or list == positionedList) and tooltip == Lines.NativeUnitTooltip()
    local unit = native and kind == "Unit"
    if list == positionedList then
        local nativePosition = native and S.Public(data) and type(data) == "table" and canaccesstable(data)
            and S.Public(data.type) and data.type == Enum.TooltipDataType.Unit
        if main or tooltip == BuffFrameTooltip or unit or nativePosition then S.Dispatch(positioner, tooltip, data) end
    end
    if not main and not unit and (not list.comparisons or tooltip ~= ShoppingTooltip1 and tooltip ~= ShoppingTooltip2) then return end
    if not S.Public(data) or type(data) ~= "table" or not canaccesstable(data) then return end
    for i = 1, #list do
        local entry = list[i]
        if entry.module.active and (main or unit or entry.comparisons) then S.Dispatch(entry.callback, tooltip, data) end
    end
end

local function CallbackList(kind)
    local list = callbacks[kind]
    if not list then
        list = {}
        callbacks[kind] = list
        local tooltipType = kind == "AllTypes" and TooltipDataProcessor.AllTypes or Enum.TooltipDataType[kind]
        TooltipDataProcessor.AddTooltipPostCall(tooltipType, function(tooltip, data)
            Run(list, kind, tooltip, data)
        end)
    end
    return list
end

-- The anchor runs before type-specific card and detail callbacks. It works
-- with the primary build's identity and never reads its content.
function Lines.SetPositioner(callback, kind)
    positioner = callback
    positionedList = callback and CallbackList(kind or "AllTypes") or nil
end

-- callback(tooltip, data) runs for one Enum.TooltipDataType name while module
-- is active. Post-calls cannot be removed, so each is registered once.
function Lines.Add(module, kind, callback, comparisons)
    local list = CallbackList(kind)
    for i = 1, #list do
        if list[i].module == module and list[i].callback == callback then return end
    end
    if comparisons then list.comparisons = true end
    list[#list + 1] = { module = module, callback = callback, comparisons = comparisons }
end

-- The main tooltip and its data while it is open and readable; the data is
-- the table Blizzard handed the post-calls of this build
-- (TooltipDataHandlerMixin:GetPrimaryTooltipData).
function Lines.Open(tooltip)
    tooltip = tooltip or GameTooltip
    if not NS.Safety.CanAccessFrame(tooltip) then return end
    local shown = tooltip:IsShown()
    if not S.Public(shown) or shown ~= true then return end
    local data = tooltip:GetPrimaryTooltipData()
    if not S.Public(data) or type(data) ~= "table" or not canaccesstable(data) then return end
    return tooltip, data
end

-- Sizes an open tooltip to lines added after its build; Show on a shown
-- tooltip only lays it out again.
function Lines.Grow(tooltip)
    tooltip:Show()
end

-- One label/value line in the Suite tooltip style; label is English text.
function Lines.Line(tooltip, label, value, r, g, b)
    tooltip:AddDoubleLine(S.Text(label), value, LABEL_R, LABEL_G, LABEL_B,
        r or VALUE_R, g or VALUE_G, b or VALUE_B)
end

-- The spell icon file ID line, which two options offer: Tooltip IDs (Alt held)
-- and Tooltip details. A tooltip build gets it once, from whichever reaches it
-- first; r, g, b color the value of the one that prints.
local iconBuild
function Lines.SpellIcon(tooltip, data, r, g, b)
    if data == iconBuild or not S.Finite(data.id) then return end
    local icon = C_Spell.GetSpellTexture(data.id)
    if not S.Finite(icon) or icon < 1 then return end
    iconBuild = data
    Lines.Line(tooltip, "Spell icon ID", tostring(math.floor(icon)), r, g, b)
end

-- The unit token of a unit tooltip, the tooltip text of its name line and the
-- data of that line, read from the UnitName line Blizzard added first (never
-- rebuilt from GUIDs).
function Lines.LeftLine(tooltip, index)
    if not NS.Safety.CanAccessFrame(tooltip) then return end
    local line = tooltip:GetLeftLine(index)
    if S.Public(line) and line and not NS.Safety.IsForbidden(line) then return line end
end

function Lines.UnitName(data, tooltip)
    local lines = data.lines
    if not S.Public(lines) or type(lines) ~= "table" or not canaccesstable(lines) then return end
    local line = lines[1]
    if not S.Public(line) or type(line) ~= "table" or not canaccesstable(line)
        or not S.Public(line.type) or line.type ~= Enum.TooltipDataLineType.UnitName then return end
    local unit = S.PublicText(line.unitToken)
    if not unit then return end
    local index = line.lineIndex
    return unit, tooltip and S.Public(index) and index == 1 and Lines.LeftLine(tooltip, 1) or nil, line
end
