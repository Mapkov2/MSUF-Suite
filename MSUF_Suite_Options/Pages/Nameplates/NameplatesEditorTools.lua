local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
-- Canvas tools and the optional Sample and background controls above the detail preview.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local ID = "nameplates"
local H = M.PreviewHelpers or {}
local Layers = P.NameplatesEditorLayers
local Elements = P.NameplatesElements
local Register = Layers.Register
local Layout = P.NameplatesPreviewLayout
local Snap = P.PreviewSnap
local Tools = {}
P.NameplatesEditorTools = Tools

-- Runtime border edges made after a sample's one-time pixel layout walk.
function Tools.PixelBorder(owner)
    local border = P.Suite.NameplateStyle.CreateBorder(owner)
    for _, edge in ipairs(border.edges or {}) do PixelLayoutRegion(edge) end
    return border
end
local RAID_MARK_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local function State() return P.NameplatesPreviewState end
local SNAP_HELP = "Snap dragged parts to nearby edges and centers, or hold Alt to place freely."

local function Button(parent, key, label, width, action)
    local button = T.Button(parent, label, width, 20)
    Layout.StyleButton(button)
    button:SetScript("OnClick", action)
    Register(button, key, label)
    return button
end

local ZOOM_HELP = "The current zoom. Click: 100%."

function Tools.RefreshSnap(ui)
    local on = Snap.Enabled()
    local button = ui.groupPreviewEnabled and ui.overviewSnap or ui.snapButton
    if button.snapOn ~= on then
        P.SetButtonText(button, Tr(on and "Snap on" or "Snap off"))
        button.snapOn = on
    end
    P.PreviewInteraction.RefreshLayerButton(button, on)
end

local function BuildSnap(ui, tools, key)
    local function Set(on)
        Snap.SetEnabled(on == true)
        Tools.RefreshSnap(ui)
        return true
    end
    local snap = Button(tools, key, "Snap on", 78, function() Set(not Snap.Enabled()) end)
    HM.SkipHistoryCheckpoint(snap)
    HM.SetCommandAction(snap, { kind = "toggle", historyMode = "none", get = Snap.Enabled, set = Set })
    if M.AddTooltip then M.AddTooltip(snap, "Snap", SNAP_HELP, { hook = true }) end
    return snap
end

local function BuildZoomTools(ui)
    local body, canvas = ui.body, ui.canvas
    local tools = CreateFrame("Frame", nil, body)
    tools:SetAllPoints(canvas)
    ui.tools = tools
    local fit = Button(tools, "fit", "Fit", 36, function() Layout.Fit(ui) end)
    local actual = Button(tools, "actual", "100%", 44, function() Layout.SetZoom(ui, 1) end)
    ui.zoomLabel = HM.GetControlLabel(actual)
    if M.AddTooltip then M.AddTooltip(actual, "Zoom", ZOOM_HELP, { hook = true }) end
    local zoomOut = Button(tools, "zoomOut", "-", 24, function() Layout.StepZoom(ui, -1) end)
    local zoomIn = Button(tools, "zoomIn", "+", 24, function() Layout.StepZoom(ui, 1) end)
    actual:SetShown(not ui.mod.spec.homes)
    ui.snapButton = BuildSnap(ui, tools, "snap")
    ui.overviewSnap = BuildSnap(ui, tools, "overviewSnap")
    ui.animateButton = Button(tools, "animate", "Animate", 68, function()
        if P.Combat() then return end
        ui.groupAnimating = not ui.groupAnimating
        ui:Paint()
    end)
    ui.overviewSnap:Hide()
    ui.animateButton:Hide()
    ui.zoomHelp = Button(tools, "help", "?", 24, function()
        if P.Combat() or ui.groupPreviewEnabled then return end
        ui.showSampleTools = not ui.showSampleTools
        ui:Layout()
    end)
    if M.AddTooltip then
        M.AddTooltip(ui.zoomHelp, "Preview", "Ctrl-scroll to zoom, or click here on a plate tab for sample and background options.", { hook = true })
    end
    local list = { fit, actual, zoomOut, zoomIn, ui.snapButton, ui.zoomHelp }
    ui.zoomControls = {}
    for index, button in ipairs(list) do
        P.PreviewCanvas.FitToolbarButton(button)
        ui.zoomControls[index] = { button, button:GetWidth() }
    end
    PixelLayoutRegion(tools)
end

local SCENARIOS = {
    { label = "Trash pack casting", role = 2, casting = true, raid = true },
    { label = "Boss with aggro", role = 4, target = true, aggro = true, raid = true },
    { label = "Quest mob", role = 1, quest = true },
    { label = "PvP player", player = true, target = true, casting = true, uninterruptible = true },
}

-- Releases the samples a settings link chose (a highlight, a status item, a
-- cast detail); the Sample menu's own states stay.
local function BeginCustomSample(ui)
    ui.sampleScenario = nil
    ui.highlightSample, ui.statusSample, ui.allStatusSamples, ui.statusOffsetSample = nil, nil, nil, nil
    ui.castSample = nil
    ui.auraSample, ui.sharedAuraText, ui.textSample, ui.editFullPlate = nil, nil, nil, nil
    ui.layerContext = "anchor"
end

local function SetType(ui, role, player)
    ui.previewRole, ui.previewRoleSource = role, P.Get(ID, "enemyPreviewRole")
    ui.enemyPlayer, ui.questSample = player == true, false
end

local function SetRaid(ui, on)
    ui.raidMarked = on
    if on then
        if not ui.raidIndex or ui.raidIndex == 0 then ui.raidIndex = 8 end
    end
end

-- The raid mark the sample shows (0: none). "~= false": the default sample
-- shows the skull while the raid mark is on the plate.
local function RaidCurrent(ui)
    if ui.raidMarked == false then return 0 end
    return State().Shown(ui, "raid") and (ui.raidIndex or 8) or 0
end
Tools.RaidCurrent = RaidCurrent

local function SampleCell(ui)
    return ui.sampleCells and ui.sampleCells[ui.sampleKind]
end

local function ShowCastDemo(ui)
    local cell = SampleCell(ui)
    ui.forceCastDemo = cell and cell.previewCastAllowed == false or nil
    Layers.SetShown(ui, "cast", true)
    Layers.SetShown(ui, "castTime", true)
    if ui.uninterruptible then Layers.SetShown(ui, "castShield", true) end
end

local function SelectScenario(ui, scenario)
    if P.Combat() then return end
    if scenario and ui.scope ~= "enemy" then P.NameplatesWorkspace.Open("enemy") end
    BeginCustomSample(ui)
    ui.forceCastDemo = nil
    if scenario then
        ui.sampleScenario = scenario
        SetType(ui, scenario.role, scenario.player)
        ui.targetSample, ui.focusSample = scenario.target == true, false
        ui.castingSample, ui.uninterruptible = scenario.casting == true, scenario.uninterruptible == true
        ui.interruptedSample, ui.mouseoverSample, ui.opacitySample = false, false, false
        if ui.castingSample then ShowCastDemo(ui) end
        ui.aggroSample, ui.questSample = scenario.aggro == true, scenario.quest == true
        SetRaid(ui, scenario.raid == true)
    end
    ui:Paint()
end

local function SampleButton(ui, parent, key, label, action)
    local button = Button(parent, key, label, 20, function(self)
        if P.Combat() then return end
        action(self)
    end)
    HM.SkipHistoryCheckpoint(button)
    return button
end

-- The plate's states (NameplatesPreviewState): the selected part first, then
-- these switches, then the default (not the target, no aggro, interruptible).
local function Target(ui) return State().Get(ui, "target") end
local function Focus(ui) return State().Get(ui, "focus") end

local function Quest(ui)
    return not ui.enemyPlayer and (State().Get(ui, "quest") or (ui.previewRole or P.Get(ID, "enemyPreviewRole")) == 5)
end

-- Casting off stops the sample's cast ("~= false"); a castbar that is on
-- shows casting by default.
local function Casting(ui)
    if ui.castingSample == false then return false end
    local cell = SampleCell(ui)
    if cell then return cell.previewCastShown == true end
    return ui.castSample ~= nil or ui.castingSample ~= false
end
local function Uninterruptible(ui) return Casting(ui) and State().Get(ui, "uninterruptible") end

local function EnemySample(ui) return ui.sampleKind == "enemy" and ui.scope ~= "neutral" end
local function FriendlySample(ui) return ui.sampleKind == "friendly" and ui.scope ~= "friendlyNpc" end
local function CanCast(ui)
    local cell = SampleCell(ui)
    return not (cell and cell.previewCastBlocked)
end
local function InterruptFeedback(ui)
    return State().Setting(State().Scope(ui), "look") ~= 2 and State().Setting(State().Scope(ui), "interruptFeedbackEnabled") == true
end
local function Field(field, after)
    return function(ui, on)
        ui[field] = on
        if after then after(ui, on) end
    end
end
local function StartCast(ui, on)
    if not on then return end
    ui.castingSample = true
    ShowCastDemo(ui)
end

-- The sample switches of the Sample menu. read: whether the sample shows
-- it; write: the new choice. A "custom" switch first releases a
-- settings-specific sample (BeginCustomSample), as the old canvas chips did.
-- They are states: Target off is a plate that is not the target (no ring, no
-- arrows); the default sample (nil) is the composite of every part that is on.
local SAMPLE_STATES = {
    { key = "targetSample", label = "Target", read = Target, write = Field("targetSample"), custom = true },
    { key = "focusSample", label = "Focus", read = Focus, write = Field("focusSample"), custom = true },
    { key = "mouseoverSample", label = "Mouseover", custom = true, write = Field("mouseoverSample"),
      read = function(ui) return ui.mouseoverSample == true end },
    { key = "castingSample", label = "Casting", read = Casting, enabled = CanCast, custom = true,
      write = Field("castingSample", function(ui, on)
          if on then ShowCastDemo(ui) else ui.uninterruptible, ui.interruptedSample, ui.forceCastDemo = false, false, nil end
      end) },
    { key = "uninterruptibleSample", label = "Uninterruptible", read = Uninterruptible, enabled = CanCast, custom = true,
      write = Field("uninterruptible", StartCast) },
    { key = "interruptedSample", label = "Interrupted", shown = InterruptFeedback, enabled = CanCast, custom = true,
      read = function(ui) return Casting(ui) and State().Get(ui, "interrupted") end,
      write = Field("interruptedSample", StartCast) },
    { key = "aggroSample", label = "Aggro", shown = function(ui) return ui.sampleKind == "enemy" and not ui.enemyPlayer end,
      custom = true, write = Field("aggroSample"),
      read = function(ui) return State().Get(ui, "aggro") end },
    { key = "questSample", label = "Quest", read = Quest, shown = EnemySample, custom = true,
      write = Field("questSample", function(ui, on)
          if on then ui.enemyPlayer = false
          elseif (ui.previewRole or P.Get(ID, "enemyPreviewRole")) == 5 then SetType(ui, 1) end
      end) },
    { key = "oocSample", label = "Out of combat", custom = true, write = Field("opacitySample"),
      read = function(ui) return ui.opacitySample == true end },
    { key = "pullSample", label = "Not in pull", custom = true,
      shown = function(ui) return ui.sampleKind == "enemy" end,
      read = function(ui) return ui.opacitySample == "pull" end,
      write = function(ui, on)
          ui.opacitySample = on and "pull" or false
          if on then ui.targetSample, ui.focusSample, ui.enemyPlayer = false, false, false end
      end },
    -- The raid mark is a submenu of its own (RaidMenu); the switch stays for links.
    { key = "raidSample", label = "Raid mark", custom = true, write = SetRaid, submenu = true,
      read = function(ui) return RaidCurrent(ui) > 0 end },
    { key = "softType", label = "Interact soft target icon", shown = function(ui) return ui.sampleKind == "enemy" end,
      read = function(ui) return ui.softInteract == true end,
      write = function(ui, on)
          ui.softInteract = on
          ui:Select(nil)
      end },
    { key = "friendlyGroup", label = "Outside your group", shown = FriendlySample, write = Field("friendlyOutsider"),
      read = function(ui) return ui.friendlyOutsider == true end },
}
local SAMPLE_BY_KEY = {}
for _, state in ipairs(SAMPLE_STATES) do SAMPLE_BY_KEY[state.key] = state end
Tools.SAMPLE_STATES = SAMPLE_STATES

function Tools.SampleShown(ui, key)
    local state = SAMPLE_BY_KEY[key]
    return state ~= nil and (not state.shown or state.shown(ui)) and (not state.enabled or state.enabled(ui))
end
function Tools.SampleActive(ui, key) return SAMPLE_BY_KEY[key].read(ui) == true end

-- Match the preview to the slider being edited. The normal setting write paints the result.
function Tools.OpacitySample(ui, key)
    if not ui or ui.groupPreviewEnabled or P.Combat() then return end
    if key == "enemyPlayerOpacity" or key == "enemyNpcOpacity" then
        local player = key == "enemyPlayerOpacity"
        if ui.enemyPlayer ~= player then
            BeginCustomSample(ui)
            SetType(ui, nil, player)
        end
    else
        local sample = key:match("FadeOutOfCombat$") and "oocSample" or "pullSample"
        BeginCustomSample(ui)
        State().Release(ui)
        SAMPLE_BY_KEY[sample].write(ui, true)
    end
end

-- Sets one sample switch (on: true or false).
function Tools.SetSample(ui, key, on)
    local state = SAMPLE_BY_KEY[key]
    if not state or P.Combat() or not Tools.SampleShown(ui, key) then return false end
    if state.custom then BeginCustomSample(ui) end
    state.write(ui, on == true)
    ui:Paint()
    return true
end

-- Turns one sample switch over, as its menu entry does.
function Tools.ToggleSample(ui, key)
    local state = SAMPLE_BY_KEY[key]
    return state ~= nil and Tools.SetSample(ui, key, state.read(ui) ~= true)
end

local function TypeCaption(ui)
    local role = P.Suite.NameplateStyle.Roles[ui.previewRole or P.Get(ID, "enemyPreviewRole")]
    local typeName = ui.enemyPlayer and "Player" or ui.questSample and "Quest" or role and role.label
    return typeName and Tr("Type: %s"):format(Tr(typeName)) or Tr("Type")
end

local function TypeRadios(ui, entry)
    for index, role in ipairs(P.Suite.NameplateStyle.Roles) do
        entry:CreateRadio(Tr(role.label), function()
            return not ui.enemyPlayer and (ui.previewRole or P.Get(ID, "enemyPreviewRole")) == index
        end, function()
            if P.Combat() then return end
            BeginCustomSample(ui)
            SetType(ui, index)
            ui:Paint()
        end)
    end
    entry:CreateRadio(Tr("Player"), function() return ui.enemyPlayer == true end, function()
        if P.Combat() then return end
        BeginCustomSample(ui)
        SetType(ui, nil, true)
        ui:Paint()
    end)
end

local function TypeMenu(ui, menu) TypeRadios(ui, menu:CreateButton(TypeCaption(ui))) end

local function ScenarioMenu(ui, menu)
    local entry = menu:CreateButton(Tr("Scenario: %s"):format(Tr(ui.sampleScenario and ui.sampleScenario.label or "Custom")))
    entry:CreateRadio(Tr("Custom"), function() return ui.sampleScenario == nil end, function() SelectScenario(ui) end)
    for _, scenario in ipairs(SCENARIOS) do
        entry:CreateRadio(Tr(scenario.label), function() return ui.sampleScenario == scenario end,
            function() SelectScenario(ui, scenario) end)
    end
end

-- The raid marks by Blizzard's own names (RAID_TARGET_n), with the mark's
-- icon in the entry and a tooltip that names it.
local function RaidName(index)
    local names = { RAID_TARGET_1, RAID_TARGET_2, RAID_TARGET_3, RAID_TARGET_4,
        RAID_TARGET_5, RAID_TARGET_6, RAID_TARGET_7, RAID_TARGET_8 }
    local name = names[index]
    -- Only a real string (a client without the global gives our own name).
    if name ~= nil and tostring(name) == name and name ~= "" then return name end
    return Tr(RAID_MARK_NAMES[index])
end

function Tools.SetRaidMark(ui, index)
    if P.Combat() then return false end
    BeginCustomSample(ui)
    SetRaid(ui, index > 0)
    if index > 0 then ui.raidIndex = index end
    ui:Paint()
    return true
end

local function RaidTip(row, title, text)
    if row and row.SetTooltip then
        row:SetTooltip(function(tooltip)
            if P.Combat() then return end
            tooltip:SetText(title)
            tooltip:AddLine(text, 1, 1, 1, true)
        end)
    end
end

local function RaidMenu(ui, menu)
    local entry = menu:CreateButton(Tr("Raid mark"))
    local off = entry:CreateRadio(Tr("No raid mark"), function() return RaidCurrent(ui) == 0 end,
        function() Tools.SetRaidMark(ui, 0) end)
    RaidTip(off, Tr("No raid mark"), Tr("The sample shows no raid mark."))
    for index = 1, 8 do
        local name = RaidName(index)
        local row = entry:CreateRadio(("|T%s%d:14:14|t %s"):format(RAID_ICON, index, name),
            function() return RaidCurrent(ui) == index end, function() Tools.SetRaidMark(ui, index) end)
        RaidTip(row, name, Tr("Shows this raid mark on the sample."))
    end
end

-- What the sample shows (the toolbar's Sample menu). Its switches set the
-- plate's states (target, casting, raid mark ...); every plate type at once
-- is the All nameplates tab.
local function FillSampleMenu(ui, menu)
    for _, state in ipairs(SAMPLE_STATES) do
        if not state.submenu and (not state.shown or state.shown(ui)) then
            local entry = menu:CreateCheckbox(Tr(state.label), function() return state.read(ui) == true end,
                function() Tools.ToggleSample(ui, state.key) end)
            if state.enabled and not state.enabled(ui) then entry:SetEnabled(false) end
        end
    end
    RaidMenu(ui, menu)
    if EnemySample(ui) then TypeMenu(ui, menu) end
    ScenarioMenu(ui, menu)
end

local function EditorShown(ui) return not ui.compact and not ui.groupPreviewEnabled end

-- The shared preview toolbar heads the preview column (NameplatesPreviewLayout
-- places it): the Sample menu and the background picker while the editor
-- shows (the All nameplates tab leaves through the tabs or a plate click).
local function BuildPlateToolbar(ui)
    local bar = P.PreviewToolbar.New(ui.body, {
        sample = { tip = "Choose what the sample shows: target, casting, raid mark, type.",
            menu = function(menu) FillSampleMenu(ui, menu) end, shown = function() return EditorShown(ui) end },
        actions = {
            -- The host's preview background picker (older hosts have none).
            { id = "background", combat = false, shown = function() return EditorShown(ui) end, build = function(parent)
                if not H.EnsurePreviewBackgroundButton then return nil end
                return H.EnsurePreviewBackgroundButton(ui.body, parent)
            end },
        },
    })
    Register(bar.sample, "groupPreview", "Sample")
    ui.previewToolbar, ui.backgroundButton = bar, bar.actions.background
end

------------------------------------------------------------------ "Show it as"
-- The common sample states as chips on the canvas, bottom left (a lit chip is on): Normal (the plain plate), My
-- target, Casting, Has aggro and the mob type (its menu) on enemy plates; Normal, My target, In my group on friendly
-- ones. The rarer states stay in the Sample menu. Over them, top left, the hint until a part is selected.
local function Plain(ui) return not Target(ui) and not State().Get(ui, "mouseover") and not ui.opacitySample end
local function Normal(ui)
    if ui.sampleKind == "friendly" then return Plain(ui) and ui.friendlyOutsider == true end
    local defaultRole = ui.scope == "neutral" and 8 or nil
    return Plain(ui) and not Casting(ui) and not State().Get(ui, "aggro") and ui.previewRole == defaultRole and not ui.enemyPlayer
end

-- The plain plate: no target, mouseover, out of combat, cast or aggro (the chip released the selected part's states).
local function SetNormal(ui)
    if P.Combat() then return end
    BeginCustomSample(ui)
    ui.targetSample, ui.focusSample, ui.aggroSample, ui.questSample = false, false, false, false
    ui.mouseoverSample, ui.hoverHealth, ui.opacitySample = false, nil, false
    ui.castingSample, ui.uninterruptible, ui.interruptedSample, ui.forceCastDemo = false, false, false, nil
    if ui.sampleKind == "friendly" then ui.friendlyOutsider = true else SetType(ui, ui.scope == "neutral" and 8 or nil) end
    ui:Paint()
end

local function TypeLabel(ui)
    local role = P.Suite.NameplateStyle.Roles[ui.previewRole or P.Get(ID, "enemyPreviewRole")]
    return ui.enemyPlayer and "Player" or role and role.label or "Type"
end

local function OnFriendly(ui) return ui.sampleKind == "friendly" end
-- A chip line: its 20 px chip and the gap to the next line.
local CHIP_LINE = 24
local SHOW_AS = {
    { key = "showNormal", label = "Normal", read = Normal, run = SetNormal },
    { key = "showTarget", label = "My target", sample = "targetSample" },
    { key = "showCasting", label = "Casting", sample = "castingSample", enemy = true },
    { key = "showAggro", label = "Has aggro", sample = "aggroSample", enemy = true },
    { key = "showGroup", label = "In my group", shown = FriendlySample, read = function(ui) return ui.friendlyOutsider ~= true end,
      run = function(ui) Tools.ToggleSample(ui, "friendlyGroup") end },
    { key = "showType", label = "Type", shown = EnemySample, menu = TypeRadios },
}
Tools.SHOW_AS = SHOW_AS

local function ChipShown(ui, chip)
    if chip.enemy and OnFriendly(ui) then return false end
    if chip.shown then return chip.shown(ui) end
    return not chip.sample or Tools.SampleShown(ui, chip.sample)
end

local function ChipOn(ui, chip)
    if chip.menu then return true end
    if chip.read then return chip.read(ui) == true end
    return Tools.SampleActive(ui, chip.sample)
end

-- A chip is a choice, never a switch that is off: an unlit one keeps the button's text, a lit one the active pill.
local function PaintChip(button, on)
    local fill, text = T.colors.pillActive or T.colors.accent, on and T.colors.pillTextActive or T.colors.text
    button.pill = button.pill or button:CreateTexture(nil, "BACKGROUND", nil, 7)
    button.pill:SetAllPoints(button)
    button.pill:SetColorTexture(fill[1], fill[2], fill[3], on and (fill[4] or 1) or 0)
    local label = HM.GetControlLabel(button)
    if label then label:SetTextColor(text[1], text[2], text[3], 1) end
    button:SetAlpha(1)
end

local function BuildShowAs(ui)
    local bar = CreateFrame("Frame", nil, ui.canvas)
    bar:SetFrameLevel(ui.canvas:GetFrameLevel() + 25)
    bar:SetPoint("BOTTOMLEFT", ui.canvas, "BOTTOMLEFT", 8, 8)
    bar:SetSize(1, 20)
    bar.caption = T.Font(bar, "GameFontDisableSmall", "Show it as", T.colors.muted, "body")
    bar.caption:SetPoint("LEFT", bar, "LEFT", 0, 0)
    bar.chips = {}
    for index, chip in ipairs(SHOW_AS) do
        local button = SampleButton(ui, bar, chip.key, chip.label, function(self)
            if chip.menu then
                P.ContextMenu(self, function(_, root) chip.menu(ui, root) end)
                return
            end
            -- The chip turns over what it shows lit, then that choice wins over the selected part's states.
            local lit = ChipOn(ui, chip)
            State().Release(ui)
            if chip.run then chip.run(ui) else Tools.SetSample(ui, chip.sample, not lit) end
        end)
        button.chip = chip
        if chip.menu then
            button.arrow = P.ArrowIcon(button, "down", 8)
            button.arrow:ClearAllPoints()
            button.arrow:SetPoint("RIGHT", button, "RIGHT", -5, 0)
        end
        bar.chips[index] = button
    end
    ui.showAs = bar
    ui.partHint = T.Font(ui.canvas, "GameFontNormal", "Click a part to change it", T.colors.text, T.EditorRole("editorSection", "body"))
    ui.partHint:SetJustifyH("LEFT")
    ui.partHint:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 12, -12)
end

-- Paint: which chips show on this plate kind, which are lit, the mob type's name.
function Tools.RefreshShowAs(ui)
    local bar = ui.showAs
    if not bar then return end
    local free = not ui.compact and not ui.groupPreviewEnabled
    bar:SetShown(free)
    if not free then return end
    -- The chips wrap at the canvas edge (a narrow window): the lines stack upwards, the first line on top.
    local start = math.ceil(bar.caption:GetStringWidth()) + 8
    local room = math.max(start + 120, (ui.canvas:GetWidth() or 0) - 112)
    local x, line, widest, placed = start, 0, 0, {}
    for _, button in ipairs(bar.chips) do
        local chip = button.chip
        local shown = ChipShown(ui, chip)
        button:SetShown(shown)
        if shown then
            if chip.menu then P.SetButtonText(button, Tr(TypeLabel(ui))) end
            PaintChip(button, not chip.menu and ChipOn(ui, chip))
            local width = Layout.FitButton(button, 160, 40)
            if button.arrow then
                width = width + 10
                button:SetWidth(width)
            end
            if x > start and x + width > room then x, line = start, line + 1 end
            placed[#placed + 1] = { button = button, x = x, line = line }
            x = x + width + 4
            widest = math.max(widest, x)
        end
    end
    for _, at in ipairs(placed) do
        at.button:ClearAllPoints()
        at.button:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", at.x, (line - at.line) * CHIP_LINE)
    end
    bar.caption:ClearAllPoints()
    bar.caption:SetPoint("LEFT", bar, "TOPLEFT", 0, -10)
    bar:SetSize(math.max(widest, start), 20 + line * CHIP_LINE)
end

function Tools.Build(ui)
    BuildZoomTools(ui)
    BuildPlateToolbar(ui)
    BuildShowAs(ui)
end

-- The layer shortcut (P.EditorChips.LayerIcon: MSUF's layer button, two stacked
-- squares; never the three dots); a click opens MSUF's layer overview for the
-- selected element.
local function LayerButton(ui, bar)
    local button = P.EditorChips.LayerIcon(bar, nil, function() return P.NameplatesEditorGeometry.LayerOptions(ui) end)
    Register(button, "selectedLayer", "Layer")
    return button
end

-- The selected part's tools top left on the canvas: Reset, Layer (the
-- layer overview, Menu/PreviewLayerMenu.lua), Both arrows (the target arrow
-- pair moves together), the aura text positions. No name chip and no Settings: the
-- click that selected the element already shows its part in the inspector.
function Tools.BuildSelection(ui)
    local bar = CreateFrame("Frame", nil, ui.canvas, "BackdropTemplate")
    ui.selectedTools = bar
    if H.ApplyPreviewChrome then H.ApplyPreviewChrome(bar, "sidebar", T) end
    bar:SetFrameLevel(ui.canvas:GetFrameLevel() + 25)
    bar:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 8, -8)
    local function Action(key, label, callback)
        return SampleButton(ui, bar, key, label, function() callback(Elements.Current(ui)) end)
    end
    bar.reset = Action("selectedReset", "Reset position", function(_, handle) if handle then ui:ResetHandle(handle) end end)
    bar.layer = LayerButton(ui, bar)
    bar.arrows = SampleButton(ui, bar, "selectedArrowPair", "Both arrows", function()
        P.NameplatesEditorGeometry.ToggleArrowPair(ui)
    end)
    if M.AddTooltip then
        M.AddTooltip(bar.arrows, "Both arrows", "Moves the two target arrows together.", { hook = true })
    end
    -- An aura group's own text positions, as its section's Position tab has them.
    local function AuraText(key, label, suffix)
        return Action(key, label, function(def) if def and def.auraContainer then ui:Edit("auras", def.handle .. suffix) end end)
    end
    bar.auraTime = AuraText("selectedAuraTime", "Cooldown text", "Time")
    bar.auraStack = AuraText("selectedAuraStack", "Stack count", "Stack")
    bar.buttons = { bar.reset, bar.layer, bar.arrows, bar.auraTime, bar.auraStack }
    PixelLayoutRegion(bar) -- after the chrome and actions exist.
    bar:Hide()
end

local function RefreshGeometryTools(ui, bar, handle)
    local Geometry = P.NameplatesEditorGeometry
    local movable = handle ~= nil and ui:CanMoveHandle(handle)
    -- MSUF's layer overview lists layer settings only: a part Blizzard orders has no Layer button there.
    bar.layer:SetShown(movable and (P.HM.LayerShortcut == nil or Geometry.LayerInfo(handle) ~= nil))
    local arrows = movable and Geometry.IsArrow(handle)
    bar.arrows:SetShown(arrows)
    if arrows then P.PreviewInteraction.RefreshLayerButton(bar.arrows, ui.statusOffsetSample == "targetPair") end
end

function Tools.RefreshSelection(ui)
    Tools.RefreshShowAs(ui)
    local bar = ui.selectedTools
    if not bar then return end
    local def, handle = Elements.Current(ui)
    local free = not ui.compact and not ui.groupPreviewEnabled
    bar:SetShown(free and (def ~= nil or handle ~= nil))
    if ui.partHint then ui.partHint:SetShown(free and (ui.mod.spec.homes or not bar:IsShown())) end
    if not bar:IsShown() then return end
    bar.reset:SetShown(handle ~= nil and (handle.keyX ~= nil or handle.keyY ~= nil) and ui:CanMoveHandle(handle))
    RefreshGeometryTools(ui, bar, handle)
    local auraGroup = def ~= nil and def.auraContainer ~= nil and Elements.On(ui, def) == true
    bar.auraTime:SetShown(auraGroup)
    bar.auraStack:SetShown(auraGroup)
end
