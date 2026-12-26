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

-- The item card copies the finished title: its post-call has to come after the helpers' one, even
-- when the first helper is switched on later.
function Lines.Reserve(kind) CallbackList(kind) end

-- The anchor runs before type-specific card and detail callbacks. It works
-- with the primary build's identity and never reads its content.
function Lines.SetPositioner(callback, kind)
    positioner = callback
    positionedList = callback and CallbackList(kind or "AllTypes") or nil
end

------------------------------------------------------------------ MSUF unit panel
-- MSUF's own unit tooltip (unit frame provider "MSUF") is a plain panel with
-- five FontStrings that no post-call reaches (MSUF_UnitTooltips.lua). The
-- host bridge reports each unit it shows there, and the Unit callbacks write
-- to a view that continues those lines and grows the panel. Its data carries
-- the panel's public line texts in the layout of Blizzard's unit data.
local PANEL_LINES = { "name", "line2", "line3", "line4", "line5" }
local PanelView, panelView, panelWatched = {}, nil, false
-- The host writes the plain name there (with <AFK> or <DND>), never a title or realm.
PanelView.plainNameLine = true

function PanelView:NumLines() return #PANEL_LINES + self.used end
function PanelView:GetPrimaryTooltipData() return self.data end

local function PanelRow(view, index)
    local row = index > #PANEL_LINES and index - #PANEL_LINES <= view.used and view.rows[index - #PANEL_LINES]
    return row or nil
end

function PanelView:GetLeftLine(index)
    if index <= #PANEL_LINES then return self.panel[PANEL_LINES[index]] end
    local row = PanelRow(self, index)
    return row and row.left
end

function PanelView:GetRightLine(index)
    local row = PanelRow(self, index)
    return row and row.right
end

function PanelView:AddDoubleLine(leftText, rightText, lr, lg, lb, rr, rg, rb)
    local index = self.used + 1
    local row = self.rows[index]
    if not row then
        local above = index == 1 and self.panel.line5 or self.rows[index - 1].left
        row = { left = self:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall"),
            right = self:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall") }
        row.left:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -2)
        row.right:SetPoint("TOPRIGHT", row.left, "TOPLEFT", self.width, 0)
        row.left:SetWordWrap(false)
        row.right:SetWordWrap(false)
        row.right:SetJustifyH("RIGHT")
        self.rows[index] = row
    end
    row.left:SetText(leftText)
    row.left:SetTextColor(lr or 1, lg or 1, lb or 1)
    row.right:SetText(rightText)
    row.right:SetTextColor(rr or 1, rg or 1, rb or 1)
    -- The value gets the room its label leaves: a long one is cut, the panel keeps its width.
    local label = row.left:GetStringWidth()
    row.right:SetWidth(math.max(24, self.width - (S.Finite(label) and label or 0) - 8))
    row.left:Show()
    row.right:Show()
    self.used = index
    self.panel:SetHeight(self.base + index * self.step)
end

-- Rows, height and the name color return to what the host drew. Like the
-- item card's panel paint, it never writes to a panel that combat protects:
-- then it answers false and the rows stay counted for a later clear.
local function ClearPanel(view)
    for i = 1, view.used do
        local row = view.rows[i]
        row.left:SetText("")
        row.right:SetText("")
        row.left:Hide()
        row.right:Hide()
    end
    if not NS.AppearancePrimitives.Safety.CanCreateRegions(view.panel, not NS.IsCombatLocked()) then return false end
    if view.used > 0 then view.panel:SetHeight(view.base) end
    view.used = 0
    local color = view.nameColor
    if color[1] then
        view.panel.name:SetTextColor(color[1], color[2], color[3], color[4])
        color[1] = nil
    end
    return true
end

local function CreatePanelView(panel)
    if not panel.name or not panel.line5 or not NS.Safety.CanAccessFrame(panel) then return end
    local view = CreateFrame("Frame", nil, panel)
    view:SetAllPoints(panel)
    for name, method in pairs(PanelView) do view[name] = method end
    local _, size = panel.line5:GetFont()
    local width = panel:GetWidth()
    view.panel, view.rows, view.used, view.nameColor = panel, {}, 0, {}
    view.step = (S.Finite(size) and size or 12) + 2
    view.width = (S.Finite(width) and width or 260) - 16
    panel:HookScript("OnHide", function()
        ClearPanel(view)
        view:Hide()
    end)
    return view
end

local function PanelData(panel, unit)
    local lines = {}
    for i = 1, #PANEL_LINES do
        lines[i] = { lineIndex = i, leftText = S.PublicText(panel[PANEL_LINES[i]]:GetText()) }
    end
    lines[1].type, lines[1].unitToken = Enum.TooltipDataLineType.UnitName, unit
    return { type = Enum.TooltipDataType.Unit, guid = S.PublicText(UnitGUID(unit)), lines = lines }
end

local function ObservePanel(panel, unit)
    local list = callbacks.Unit
    if not list then return end
    local first
    for i = 1, #list do
        if list[i].module.active then first = i break end
    end
    if not panelView or panelView.panel ~= panel then
        if not first then return end
        panelView = CreatePanelView(panel)
    end
    local view = panelView
    if not view then return end
    if not ClearPanel(view) or not first then
        view:Hide()
        return
    end
    local height = panel:GetHeight()
    if not S.Finite(height) then return end
    view.base = height
    local color = view.nameColor
    color[1], color[2], color[3], color[4] = NS.AppearancePrimitives.Safety.ReadColor(panel.name, "GetTextColor")
    view.data = PanelData(panel, unit)
    view:Show()
    for i = first, #list do
        local entry = list[i]
        if entry.module.active then S.Dispatch(entry.callback, view, view.data) end
    end
end

-- The MSUF unit panel view while one exists, for lines added to an open panel (Lines.Open).
function Lines.UnitPanel() return panelView end

-- callback(tooltip, data) runs for one Enum.TooltipDataType name while module
-- is active. Post-calls cannot be removed, so each is registered once.
-- Unit callbacks also run for the MSUF unit panel.
function Lines.Add(module, kind, callback, comparisons)
    local host = NS.HostBridge
    if kind == "Unit" and not panelWatched and host and host.SetUnitFrameTooltipPanelObserver then
        panelWatched = host.SetUnitFrameTooltipPanelObserver(ObservePanel, "lines") == true
    end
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

-- Blizzard's IsTooltipType compares the type in our context, and the type of a restricted aura is secret there.
function Lines.IsType(tooltip, kind)
    local data = tooltip:GetPrimaryTooltipData()
    if not S.Public(data) or type(data) ~= "table" or not canaccesstable(data) then return false end
    return S.Public(data.type) and data.type == Enum.TooltipDataType[kind]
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
