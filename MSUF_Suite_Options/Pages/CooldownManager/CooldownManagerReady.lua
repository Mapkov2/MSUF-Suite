local _, P = ...
local Page, CDM, Tr = P.CDMPage, P.Suite.CDM, P.Tr
local ID, PAGE = Page.ID, Page.PAGE
local rules = P.catalog[ID].rules
local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local function Get(key) return P.Get(ID, key) end
local function Available(slot)
    return not P.Combat() and Page.Running() and Get("enabled") and Page.IsOn(slot)
end
local function Move()
    if not P.Combat() and P.RuleEnabled(ID, rules.pulseX) then P.MoveOnScreen(ID, "readyPulse", true) end
end
local function Register(env, row, button, key)
    row.widgets[#row.widgets + 1] = button
    P.M.RegisterControlMetadata(button, P.Meta(PAGE, ID, key, "setting", env.sectionId), rules[key].label)
end
function Page.PulsePosition(env, row)
    local button = Page.Button(row.frame, "Move in Edit Mode", env.controlWidth, 24, Move)
    button:SetPoint("TOPLEFT", 16, 0)
    for _, key in ipairs(row.keys) do
        local hit = CreateFrame("Frame", nil, row.frame)
        hit:SetAllPoints(button)
        Register(env, row, hit, key)
    end
    P.M.TrackRefresh(env.ctx, function()
        button:SetEnabled(Page.Running() and P.EditModeReady() and P.RuleEnabled(ID, rules.pulseX))
    end)
    return -26
end

-- One set of tools per canvas. The preview has no connection to live alerts.
local function Clear(tools)
    local host = tools.host
    if tools.timer then tools.timer:Cancel() tools.timer = nil end
    host:SetScript("OnUpdate", nil)
    host.dragX = nil
    host:EnableMouse(false)
    if host.rim then host.rim:Hide() end
    if tools.slot then tools.render(host, tools.slot) end
    tools.playing, tools.motion, tools.flashStyle = nil, nil, nil
end
local function Clamp(value, bound)
    return max(-bound, min(bound, floor(value + .5)))
end
local function Place(host, x, y)
    host.x, host.y = Clamp(x, host.limitX), Clamp(y, host.limitY)
    host:ClearAllPoints()
    host:SetPoint("CENTER", host.tools, "CENTER", host.x * host.factor, host.y * host.factor)
end
-- Edit Mode places the pulse anywhere on the screen. On an axis whose saved place lies past the canvas
-- (held) the sample stands at the edge: it stays there until it is pulled clearly, in screen pixels.
local PULL = 12
local function Along(start, moved, unit, held)
    return held and abs(moved) < PULL and start or start + moved / unit
end
local function Drag(host)
    if P.Combat() then host.tools:Hide() return end
    local x, y = Page.Cursor()
    if not x or not host.dragX then return end
    Place(host, Along(host.startX, x - host.dragX, host.unit, host.heldX), Along(host.startY, y - host.dragY, host.unit, host.heldY))
end
local function Begin(host)
    if P.Combat() then return end
    host.dragX, host.dragY = Page.Cursor()
    if not host.dragX then return end
    host.startX, host.startY = host.x, host.y
    host.heldX, host.heldY = abs(Get("pulseX")) > host.limitX, abs(Get("pulseY")) > host.limitY
    host.unit = Page.Scale(host) * host.factor
    host:SetScript("OnUpdate", Drag)
end
local function Drop(host)
    if not host.dragX then return end
    Drag(host)
    host:SetScript("OnUpdate", nil)
    host.dragX = nil
    if not host:IsVisible() or not Available(host.tools.slot) then return end
    -- An axis that did not move keeps its saved place, which the canvas may not reach.
    local x, y = host.x ~= host.startX and host.x or nil, host.y ~= host.startY and host.y or nil
    if x or y then P.SetMany(ID, { pulseX = x, pulseY = y }, Tr("Ready pulse")) end
end

local function Sample(tools, count, still)
    local ui, host = tools.ui, tools.host
    local frame = ui.readyHolder
    if not frame or not Available(tools.slot) or not tools:IsVisible() then return end
    local i = 1
    for j = 1, frame.count or 0 do
        local fake = frame.fakes[j]
        if fake and fake.real and fake.real.charges then i = j break end
    end
    local width, height = max(40, tools:GetWidth()), max(40, tools:GetHeight())
    local size = Get("pulseSize") * Get("globalScale") / 100
    local factor = min(Page.Scale(UIParent) / Page.Scale(tools), width / (size + 32), height / (size + 56))
    host.factor = factor
    host.limitX = max(0, min(rules.pulseX.max, floor((width - 16) / factor / 2 - size / 2)))
    host.limitY = max(0, min(rules.pulseY.max, floor((height - 42) / factor / 2 - size / 2)))
    host:SetSize(size * factor, size * factor)
    Place(host, Get("pulseX"), Get("pulseY"))
    host:EnableMouse(still == true)
    host.rim:SetShown(still == true)
    tools.render(host, tools.slot, {
        target = tools.aura and frame or frame.items[i], texture = frame.textures[i] or Page.QUESTION,
        flashStyle = tools.flashStyle,
        name = frame.names[i] or Tr("Ready pulse"), size = size * factor, count = count, still = still, motion = tools.motion,
    })
end

local function Play(tools, series, motion)
    if not Available(tools.slot) or not tools:IsVisible() then return end
    Clear(tools)
    tools.playing, tools.motion = true, motion
    local trigger = series and Get(CDM.KEYS[tools.slot].readyTrigger)
    local seconds = max(Get("pulseHold") + .7, .85)
    local function Finish()
        tools.timer, tools.playing, tools.motion = nil, nil, nil
        if tools.positioning then Sample(tools, not tools.aura and 1 or nil, true) end
    end
    if trigger ~= 3 then Sample(tools, not tools.aura and 1 or nil) end
    if series and trigger ~= 2 then
        tools.timer = C_Timer.NewTimer(seconds, function()
            Sample(tools, 2)
            tools.timer = C_Timer.NewTimer(seconds, Finish)
        end)
    else
        tools.timer = C_Timer.NewTimer(seconds, Finish)
    end
end

local function Tools(ui)
    local tools = CreateFrame("Frame", nil, ui.canvas)
    tools:SetFrameLevel(ui.canvas:GetFrameLevel() + 46)
    local host = CreateFrame("Button", nil, tools)
    tools.ui, tools.host, host.tools = ui, host, tools
    tools.render = P.S.CooldownManagerPreviewReady
    host:RegisterForDrag("LeftButton")
    host:SetScript("OnDragStart", Begin)
    host:SetScript("OnDragStop", Drop)
    host:SetScript("OnEnter", function() Page.ShowTip(host, Tr("Ready pulse"), Tr("Drag to move")) end)
    host:SetScript("OnLeave", Page.HideTip)
    host.rim = CreateFrame("Frame", nil, host)
    host.rim:SetFrameLevel(host:GetFrameLevel() + 4)
    host.rim:SetPoint("TOPLEFT", host, "TOPLEFT", -3, 3)
    host.rim:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 3, -3)
    P.PreviewInteraction.Outline(host.rim, true)
    host.rim:Hide()
    host:EnableMouse(false)
    tools.test = Page.Button(tools, "Test", 64, 23, function() Play(tools) end)
    tools.test:SetPoint("TOPRIGHT", ui.canvas, "TOPRIGHT", -7, -6)
    tools.charges = Page.Button(tools, "", 118, 23, function() Play(tools, true) end)
    Page.ButtonText(tools.charges, Tr("Test") .. " 0 › 1 › 2")
    tools.charges:SetPoint("RIGHT", tools.test, "LEFT", -5, 0)
    tools:SetScript("OnHide", Clear)
    ui.readyTools = tools
    return tools
end
local function Preview(self)
    local ui, slot = self.ui, self.slot
    local tools = ui.readyTools
    if not self.row.frame:IsVisible() or not ui.live or ui.scope ~= slot or not ui.readyHolder
        or not (self.flash or self.pulse) or not Available(slot) then
        if tools and tools.owner == self and tools:IsShown() then
            Clear(tools)
            tools:Hide()
        end
        return
    end
    tools = tools or Tools(ui)
    local positioning = self.pulse and self.screen
    if tools.owner ~= self or tools.positioning ~= positioning or tools.mode ~= self.mode then Clear(tools) end
    tools.owner, tools.slot, tools.positioning, tools.mode = self, slot, positioning, self.mode
    tools.aura = self.aura
    tools:ClearAllPoints()
    tools:SetPoint("TOPLEFT", ui.canvas, "TOPLEFT", 0, -34)
    tools:SetPoint("BOTTOMRIGHT", ui.canvas, "BOTTOMRIGHT", 0, ui.bottomInset or 34)
    tools.charges:SetShown(not self.aura)
    tools:Show()
    if positioning and not tools.playing and not tools.host.dragX then Sample(tools, not self.aura and 1 or nil, true) end
    -- A changed flash or pulse plays once (CooldownManagerSamples.lua).
    local setting = ui.samplePlay
    if setting then
        ui.samplePlay = nil
        Play(tools, setting == "readyTrigger" and not self.aura)
    end
end
-- All bars: a changed pulse setting plays on the first bar that pulses.
function Page.PlayOverviewPulse(ui)
    ui.samplePlay = nil
    local render = P.S.CooldownManagerPreviewReady
    for _, info in ipairs(CDM.SLOTS) do
        local slot = info.key
        local button = ui.overview[slot]
        local frame = button and button.rendered and Get(CDM.KEYS[slot].readyPulse) and Available(slot) and button.holder
        if frame then -- drawn by the runtime, which also brings render
            local host = ui.pulseHost or CreateFrame("Frame", nil, ui.overviewGroup)
            ui.pulseHost = host
            host:SetFrameLevel(ui.canvas:GetFrameLevel() + 46)
            host:SetPoint("CENTER", ui.overviewGroup, "CENTER", 0, 0)
            local size = min(Get("pulseSize") * Get("globalScale") / 100, max(40, ui.overviewGroup:GetHeight() - 56))
            host:SetSize(size, size)
            return render(host, slot, { texture = frame.textures[1] or Page.QUESTION, name = frame.names[1] or Tr("Ready pulse"),
                size = size, count = 1 })
        end
    end
end

-- Each band uses the existing controls and history. Only the active
-- effect takes vertical space. Screen settings always use shared keys.
local function Field(self, key, label)
    local field = P.RuleRow(PAGE, ID, rules[key], nil, self.section)
    if key:find("^pulse") then field.isEnabled = self.pulseGate end
    if label then field.label = Tr(label) end
    return field
end
local function Band(self, name, rows)
    local body = CreateFrame("Frame", nil, self.row.frame)
    local grid = P.W.SettingsRows(self.ctx, body, { x = 0, y = 0, width = self.width, columns = #rows, rows = rows })
    for _, widget in ipairs(grid.list) do self.row.widgets[#self.row.widgets + 1] = widget end
    body:SetSize(self.width, -grid.bottomY)
    self[name] = body
    return grid
end
local function Animation(self, name, key, label)
    local field = Field(self, key, label)
    -- Focus includes the saved choice. Opening the list alone is silent.
    field.previewModule = nil
    local grid = Band(self, name, { field })
    local choice = grid.controls[field.id]
    P.HM.SetDropdownFocus(choice, function(item, _, automatic)
        local tools = self.ui.readyTools
        if not tools or tools.owner ~= self or not self[name]:IsVisible() then return end
        if item and not automatic then
            if name == "motion" then return Play(tools, false, item.value) end
            -- A flash ends on its own. It needs no screen sample or hold timer.
            Clear(tools)
            tools.flashStyle = item.value
            Sample(tools)
        elseif tools.motion or tools.flashStyle then
            Clear(tools)
            if tools.positioning then Sample(tools, not tools.aura and 1 or nil, true) end
        end
    end)
    if not P.supportsDropdownPreview then choice:HookScript("OnClick", P.HM.FollowDropdownRows) end
end
local function Relayout(self)
    local settings = self.ui.mod.allSettings
    local panel = settings.Current(self.ui)
    if panel then settings.Layout(self.ui, panel) end
end
local function Details(self)
    local keys = self.keys
    -- All screen fields share one active-bar check per refresh.
    self.pulseGate = function(explain)
        if explain then return P.RuleEnabled(ID, rules.pulseName, nil, true) end
        return self.pulseEnabled
    end
    if keys.readyTrigger then Band(self, "trigger", { Field(self, keys.readyTrigger, "Trigger") }) end
    Animation(self, "style", keys.flashStyle)
    Band(self, "duration", { Field(self, keys.flashTime) })
    Animation(self, "motion", "pulseMotion", "Animation")
    Band(self, "size", { Field(self, "pulseSize", "Size"), Field(self, "pulseHold", "Hold (s)") })
    local labels = { Field(self, "pulseName", "Spell name") }
    local custom = Page.SlotInfo(self.slot).custom
    if custom or not self.aura then labels[2] = Field(self, "pulseCount", "Charges") end
    local grid = Band(self, "labels", labels)
    if custom then self.pulseCount = grid.controls[labels[2].id] end
    if custom or self.aura then
        self.gain = Page.Label(self.row.frame, "GameFontDisableSmall", Tr("On aura gain"), "muted")
        self.gain:SetSize(self.width, 18)
    end
    Band(self, "combat", { Field(self, "pulseCombat") })
    local tabs = CreateFrame("Frame", nil, self.row.frame)
    tabs:SetSize(self.width, 22)
    local function Tab(button)
        self.preferFlash = button == self.bar
        self:Refresh()
        Relayout(self)
    end
    self.tabs = tabs
    self.bar = Page.Button(tabs, "Bar", 76, 22, Tab)
    self.display = Page.Button(tabs, "Screen", 86, 22, Tab)
    self.bar:SetPoint("LEFT")
    self.display:SetPoint("LEFT", self.bar, "RIGHT", 4, 0)
    local position = CreateFrame("Frame", nil, self.row.frame)
    position:SetSize(self.width, 24)
    self.position = position
    self.move = Page.Button(position, "Edit Mode", self.width - 92, 24, Move)
    self.move:SetPoint("RIGHT")
    self.shared = Page.Label(position, "GameFontDisableSmall", "All bars", "muted")
    self.shared:SetWidth(88)
    self.shared:SetPoint("LEFT")
end
local function PlaceBand(self, name, show, y)
    local band = self[name]
    if not band then return y end
    band:SetShown(show == true)
    if not show then return y end
    band:ClearAllPoints()
    band:SetPoint("TOPLEFT", self.row.frame, "TOPLEFT", 16, -y)
    return y + band:GetHeight() + 4
end
local function Refresh(self)
    local row, keys = self.row, self.keys
    self.aura = Page.Kind(self.slot) ~= CDM.KIND.COOLDOWN
    local available = Available(self.slot)
    local digits = keys.digitsOnly and Get(keys.digitsOnly) and Page.Relevant(self.slot, "digitsOnly")
    self.flash, self.pulse = Get(keys.bling) and not digits, Get(keys.readyPulse)
    local flash, pulse = self.flash, self.pulse
    local bar = flash and (not pulse or self.preferFlash == true)
    local screen = pulse and not bar
    self.mode, self.screen = (flash and 1 or 0) + (pulse and 2 or 0), screen
    for mode, button in pairs(self.buttons) do
        button:SetActive(mode == self.mode)
        button:SetEnabled(available and (not digits or mode == 0 or mode == 2))
    end
    local advanced = bar and Get(keys.flashStyle) ~= 1
    if not self.tabs and (flash or pulse) then
        local first = #row.widgets + 1
        self.details = self.ui.mod.rows.Capture(self.ctx, Details, self)
        for i = first, #row.widgets do
            row.widgets[i]._msufSuiteEditorRow = row
        end
    end
    if self.details and (flash or pulse) then
        self.pulseEnabled = pulse and P.RuleEnabled(ID, rules.pulseName)
        for _, refresh in ipairs(self.details) do refresh() end
    end
    if self.tabs then
        if self.pulseCount and self.countForAura ~= self.aura then
            self.countForAura = self.aura
            P.W.SetControlShown(self.pulseCount, not self.aura)
        end
        self.bar:SetActive(bar)
        self.display:SetActive(screen)
        self.move:SetEnabled(screen and available and P.EditModeReady())
    end
    local y = PlaceBand(self, "trigger", (flash or pulse) and not self.aura, 30)
    y = PlaceBand(self, "gain", (flash or pulse) and self.aura, y)
    y = PlaceBand(self, "tabs", flash and pulse, y)
    y = PlaceBand(self, "style", bar, y)
    y = PlaceBand(self, "duration", advanced, y)
    y = PlaceBand(self, "motion", screen, y)
    y = PlaceBand(self, "size", screen, y)
    y = PlaceBand(self, "position", screen, y)
    y = PlaceBand(self, "labels", screen, y)
    y = PlaceBand(self, "combat", screen, y)
    if row.height and y ~= self.height then
        row.height = row.height + y - self.height
        row.frame:SetHeight(row.height)
    end
    self.height = y
    if row.frame:IsVisible() then
        self.ui.readyEditor = self
        self:Preview()
    end
    return -y
end

function Page.ReadyEditor(env, row, spec)
    local slot = rules[spec.keys[1]].slot
    local self = { ui = env.ui, slot = slot, keys = CDM.KEYS[slot], row = row, buttons = {}, ctx = env.ctx,
        section = env.sectionId, width = env.controlWidth, Refresh = Refresh, Preview = Preview }
    local function Select(button)
        if not Available(self.slot) then return end
        local digits = self.keys.digitsOnly and Get(self.keys.digitsOnly) and Page.Relevant(self.slot, "digitsOnly")
        local mode = button.mode
        if digits and mode ~= 0 and mode ~= 2 then return end
        local values = { [self.keys.bling] = mode == 1 or mode == 3, [self.keys.readyPulse] = mode >= 2 }
        self.preferFlash = false
        P.SetMany(ID, values, Tr("When ready"))
        self:Refresh()
        Relayout(self)
    end
    local width = (self.width - 12) / 4
    for index, name in ipairs({ Tr("Off"), Tr("Flash"), Tr("Pulse"), Tr("Both") }) do
        local button = Page.Button(row.frame, "", width, 25, Select)
        Page.ButtonText(button, name)
        P.HM.MarkSegmentChoice(button)
        button.mode = index - 1
        self.buttons[button.mode] = button
        button:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + (width + 4) * button.mode, 0)
    end
    Register(env, row, self.buttons[1], self.keys.bling)
    Register(env, row, self.buttons[2], self.keys.readyPulse)
    row.frame:HookScript("OnHide", function()
        if self.ui.readyEditor == self then
            self.ui.readyEditor = nil
            if self.ui.readyTools then self.ui.readyTools:Hide() end
        end
    end)
    local function Update() return self:Refresh() end
    row.frame:HookScript("OnShow", Update)
    P.M.TrackRefresh(env.ctx, Update)
    return Update()
end
