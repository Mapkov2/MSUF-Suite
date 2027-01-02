local _, P = ...
-- Cooldown manager page: docked editor for the selected
-- bar. The runtime draws the bar with its own icon and layout code; the stage
-- cancels the menu's scale so the bar shows at its in-game size. Bar chips
-- select a bar and take dropped spells; the drawn icons are edited in place
-- through the buttons of CooldownManagerPreviewIcons.lua (loaded first).
local Page, HM = P.CDMPage, P.HM
local S, M, W, T, Tr = P.S, P.M, P.W, P.T, P.Tr
local ID, PAGE = Page.ID, Page.PAGE
local SLOTS = P.Suite.CDM.SLOTS
local SECTION = Page.PREVIEW_SECTION
local COMPACT, EXPANDED, STRIP_ROW = 300, 460, 30
-- The hint or note under the canvas and the rim around the selected bar.
local LINE, RIM = 42, 6
local PLUS, PLUS_GAP = Page.PREVIEW_PLUS, Page.PREVIEW_PLUS_GAP
local max, min, floor, format = math.max, math.min, math.floor, string.format
local Kit = P.Suite.PreviewKit
local BuildDrag, DragCancel, NewHit = Page.BuildPreviewIcons, Page.CancelPreviewDrag, Page.NewPreviewHit
local PaintHits, PaintMarks, FollowPopover = Page.PaintPreviewIcons, Page.PaintPreviewMarks, Page.FollowPreviewPopover
-- English source text, each one translated as a whole (T.Font translates the
-- hint line, the tip goes through Tr), so every language orders its parts.
local LIVE_HINT = "Click HUD or preview icons to edit; + adds spells."
local SIM_HINT = "Plays sample cooldowns, glows and buffs on your bars while this page is open."
local TIP = "Left-click: settings \194\183 Drag: reorder \194\183 Middle-click: remove"

-- One list, one menu canvas. Do not use the popup anchor: it can be a
-- list row or even a live HUD icon rather than the canvas being edited.
local glowStage
function Page.EndGlowPreview()
    if Page.dotGlowKey then Page.DotGlow() end
    if glowStage then
        S.CooldownManagerPreviewGlow(glowStage)
        glowStage = nil
    end
end
function Page.OpenGlowStyles(button, menu, current, pick)
    if not S.CooldownManagerPreviewGlow then return W.OpenDropdown(button, menu, current, pick) end
    local pop = Page.popover
    local key, slot, notified = pop.key, pop.slot, false
    local function Focus(item)
        notified = true
        local ui = Page.ui
        if not item or not ui or not ui.live or not ui.stage or P.Combat() or not pop:IsShown()
            or pop.key ~= key or pop.slot ~= slot then return Page.EndGlowPreview() end
        if pop.dot then return Page.DotGlow(key, item.value) end
        if Page.selected ~= slot then return Page.EndGlowPreview() end
        if glowStage ~= ui.stage then Page.EndGlowPreview() end
        glowStage = ui.stage
        S.CooldownManagerPreviewGlow(glowStage, slot, key, item.value)
    end
    HM.SetDropdownFocus(button, Focus)
    local opened = W.OpenDropdown(button, menu, current, function(value)
        Page.EndGlowPreview()
        pick(value)
    end)
    if opened and not notified then HM.FollowDropdownRows(button) end
end

-- Resolve only this spell on a private copy. Shared edits still respect
-- spec overrides, including the explicit "follow bar" choices.
function Page.BindSpellChoice(owner, field, zero)
    if not P.supportsDropdownPreview then return end
    local pop = Page.popover
    local slot, key, scope, spec = pop.slot, pop.key, Page.spellSpecScope, Page.Spec()
    local function Trial(value)
        if not pop:IsShown() or pop.key ~= key or pop.slot ~= slot or not pop.dot and Page.selected ~= slot
            or scope ~= Page.spellSpecScope or Page.Spec() ~= spec then return end
        if zero == "" then
            if value == "" and not scope then value = nil end
        else
            value = tonumber(value) or 0
            if value == 0 then value = scope and zero or nil end
        end
        local data = Page.SpellOverrides()
        local choices = { e = { [key] = data.e[key] } }
        if spec and data.s and data.s[spec] then choices.s = { [spec] = { [key] = data.s[spec][key] } } end
        local map = Page.SpellEditMap(choices, true)
        if not map then return end
        local fields = {}
        for k, v in pairs(map[key] or {}) do fields[k] = v end
        fields[field], map[key] = value, fields
        local resolved = spec and P.Suite.CDM.EffectiveSpells(choices, spec) or choices.e
        return { spellPreview = { slot = slot, key = key, field = field, fields = resolved[key] or {} } }
    end
    P.BindDropdownPreview(owner, { previewModule = ID, previewKey = function() return "spellPreview" end, previewValues = Trial })
end

------------------------------------------------------------------ activation
-- The runtime keeps every bar visible while the page is open (rules
-- suspended) and stops its sample animation when the page closes. Idempotent:
-- the preview repaint calls it too, so enabling the module while the page is
-- open (or a runtime that loaded after combat) starts the preview mode.
function Page.Activate()
    if P.Combat() then return end
    Page.EnsureRuntime()
    if S.CooldownManagerSetPreview and S.CooldownManagerSetPreview(true, Page.Select, Page.RefreshScreenEditor) ~= false then Page.previewOn = true end
    -- The runtime ends the simulation on its own (combat, module off); the
    -- toggle shows what actually runs.
    if Page.simulating and S.CooldownManagerSimulate then
        Page.simulating = S.CooldownManagerSimulate(true) == true
    end
end
-- Each layout of the page (Menu2 keeps one per window size) owns its own
-- stage. Only the layout that is live turns the preview mode off, so a
-- cached layout hiding late never stops the one on screen.
function Page.Deactivate(ui)
    ui = ui or Page.ui
    if ui and ui.readyTools then ui.readyTools:Hide() end
    local stage = ui and ui.stage
    if ui and ui.overview then Page.ReleaseOverview(ui) end
    if stage and S.CooldownManagerReleasePreview then S.CooldownManagerReleasePreview(stage) end
    if ui then ui.live, ui.cdmLayoutPending, ui.cdmShownRevision, ui.hitData = false, nil, nil, nil end
    if ui and Page.ui ~= ui then return end
    Page.RefreshScreenEditor(false)
    if ui then ui.screenEditor = nil end
    -- The page hiding ends a pending spell-option search.
    Page.ClearSpellSearch()
    if Page.simulating and S.CooldownManagerSimulate then S.CooldownManagerSimulate(false) end
    Page.simulating = false
    if S.CooldownManagerSetPreview then S.CooldownManagerSetPreview(false) end
    Page.previewOn = false
    Page.ClosePopups()
    -- The note's 8 s timer never outlives the page.
    Page.ClearNote()
end
function Page.SetSimulate(on)
    if P.Combat() or not S.CooldownManagerSimulate then return false end
    -- The runtime refuses while the module is off or in combat.
    Page.simulating = S.CooldownManagerSimulate(on == true) == true
    P.Refresh()
    return Page.simulating
end

------------------------------------------------------------------ bar chips
function Page.ChipUnderCursor()
    local chips = Page.ui and Page.ui.chips
    if not chips then return nil end
    for i = 1, #SLOTS do
        local chip = chips[SLOTS[i].key]
        if chip and chip:IsVisible() and chip:IsMouseOver() then return chip.slot end
    end
end
function Page.HighlightChip(slot)
    local chips = Page.ui and Page.ui.chips
    if not chips then return end
    for i = 1, #SLOTS do
        local chip = chips[SLOTS[i].key]
        if chip then chip.drop:SetShown(slot ~= nil and chip.slot == slot) end
    end
end

-- Custom bars show a dropdown arrow and open their actions on either click.
-- A left click also selects the bar for the editor below.
local function ChipClick(self, button)
    if P.Combat() then return end
    if self.add then
        Page.OpenAddBar(self)
        return
    end
    if button == "RightButton" then
        Page.OpenBarMenu(self, self.slot)
        return
    end
    P.HM.Navigate(Page.Select, self.slot)
    if not self.tab and Page.SlotInfo(self.slot).custom then Page.OpenBarMenu(self, self.slot) end
end
local function ChipEnter(self)
    if self.add then
        Page.ShowTip(self, Tr("Add a bar"), Tr("Up to six custom bars for cooldowns, buff icons or timer bars."))
        return
    end
    local slot = self.slot
    local state = Page.KindName(Page.Kind(slot)) .. (Page.IsOn(slot) and "" or (" - " .. Tr("off")))
    local hint
    if not self.tab and Page.SlotInfo(slot).custom then
        hint = Tr("Left-click: select and open actions \194\183 Drop a spell to move it here", true)
    else
        hint = Tr("Left-click: edit \194\183 Right-click: actions \194\183 Drop a spell to move it here", true)
    end
    Page.ShowTip(self, Page.BarName(slot), state, hint)
end
local function ChipLeave(self) Page.HideTip(self) end
local function NewChip(ui, slot)
    local chip = Page.Button(ui.strip, "", 96, 26, ChipClick)
    if slot then
        HM.MarkSegmentChoice(chip)
        if Page.SlotInfo(slot).custom then Page.Chevron(chip) end
    else
        T.SkinSuccessButton(chip)
    end
    if chip.RegisterForClicks then chip:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    chip.slot = slot
    chip.drop = chip:CreateTexture(nil, "OVERLAY")
    chip.drop:SetAllPoints(chip)
    local r, g, b = Page.Accent()
    chip.drop:SetColorTexture(r, g, b, 0.35)
    chip.drop:Hide()
    chip:HookScript("OnEnter", ChipEnter)
    chip:HookScript("OnLeave", ChipLeave)
    if M.RegisterControlMetadata then
        local info = slot and Page.SlotInfo(slot)
        local key = not slot and ui.mod and "editor.add" or "preview.bar." .. (slot or "add")
        M.RegisterControlMetadata(chip, P.Meta(PAGE, ID, key, "action", SECTION),
            info and info.title or "Add a bar", "button")
    end
    return chip
end
-- Measures a chip when its caption changes and moves it when its place
-- changes: a repaint of the same strip writes nothing.
local function PlaceChip(ui, chip, text, x, row, width, remeasure)
    local changed = chip._cdmText ~= text
    if changed then
        chip._cdmText = text
        Page.ButtonText(chip, text)
    end
    if changed or remeasure then
        local maxWidth = chip.slot and Page.SlotInfo(chip.slot).custom and math.min(170, width) or width
        local w = math.min(maxWidth, P.MenuWorkspace.TabWidth(chip, 64))
        if chip._cdmWidth ~= w then
            chip._cdmWidth = w
            chip:SetWidth(w)
        end
    end
    local w = chip._cdmWidth
    if x > 0 and x + w > width then x, row = 0, row + 1 end
    if chip._cdmX ~= x or chip._cdmRow ~= row then
        chip._cdmX, chip._cdmRow = x, row
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", ui.strip, "TOPLEFT", x, -row * STRIP_ROW)
    end
    return x + w + 4, row
end
Page.NewTab, Page.PlaceTab = NewChip, PlaceChip
local function ShowChip(chip, show)
    if chip._cdmShown ~= show then
        chip._cdmShown = show
        chip:SetShown(show)
    end
end
-- Every listed bar: shown ones, the built-in bars and custom bars that were
-- set up; bars that are off are dimmed. Returns the strip height.
local function PaintStrip(ui, width, remeasure)
    if ui.stripPicker then
        ShowChip(ui.addChip, Page.FreeCustom() ~= nil)
        return 48
    end
    local x, row = 0, 0
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local chip = ui.chips[slot]
        local show = Page.Listed(slot)
        ShowChip(chip, show)
        if show then
            x, row = PlaceChip(ui, chip, Page.BarName(slot), x, row, width, remeasure)
            local active, alpha = slot == Page.selected, Page.IsOn(slot) and 1 or 0.5
            if chip._cdmActive ~= active then
                chip._cdmActive = active
                chip:SetActive(active)
            end
            if chip._cdmAlpha ~= alpha then
                chip._cdmAlpha = alpha
                chip:SetAlpha(alpha)
            end
        end
    end
    local add = ui.addChip
    local free = Page.FreeCustom() ~= nil
    ShowChip(add, free)
    if free then x, row = PlaceChip(ui, add, Tr("+ Add bar"), x, row, width, remeasure) end
    local height = (row + 1) * STRIP_ROW
    if ui.stripHeight ~= height then
        ui.stripHeight = height
        ui.strip:SetHeight(height)
    end
    return height
end

------------------------------------------------------------------ preview
-- Center the bar and its add button together.
local function PlacePreview(frame, stage, x, y, own)
    local scale = max(own, 0.001)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", stage, "CENTER", x / scale, y / scale)
end
local function HandleTip(self, entering)
    if not entering then
        self.hover:Hide()
        Page.HideTip(self)
        return
    end
    if P.Combat() then return end
    self.hover:Show()
    local slot = Page.selected
    Page.ShowTip(self, Page.BarName(slot), Tr("Rows and size"))
end

local function StatusText(spec, specName)
    if not spec then spec, specName = Page.Spec() end
    local slot = Page.selected
    local text = specName and format(Tr("Spells for %s."), specName) or ""
    if Page.ForeignSpec() then
        return text .. "  " .. Tr("Offline view: talent choices and equipped items are not available.")
    end
    if not Page.IsOn(slot) then
        text = text .. "  " .. Tr("This bar is off.")
    elseif Page.Movable(slot) then
        local label = P.Get(ID, Page.Key("anchor")) == P.Suite.CDM.ANCHOR.FREE and "Position X %d, Y %d." or "X %d, Y %d from where it attaches."
        text = text .. "  " .. format(Tr(label), P.Get(ID, Page.Key("x")), P.Get(ID, Page.Key("y")))
    end
    local status = not Page.ForeignSpec() and S.CooldownManagerStatus and S.CooldownManagerStatus()
    if type(status) == "string" and status ~= "" then text = text .. "  " .. status end
    return text
end


------------------------------------------------------------------ build
-- Toolbar: a short hint and Simulate, whose tooltip says why it is greyed.
local function SimulateEnter(self)
    Page.ShowTip(self, Tr("Simulate"), Tr(SIM_HINT),
        not Page.Running() and Tr("Turn on the Cooldown Manager switch at the top to play it.") or nil)
end
local function BuildToolbar(ui, toolbar)
    local simulate = Page.Button(toolbar, "Simulate", 84, 22, function() Page.SetSimulate(not Page.simulating) end)
    simulate:SetPoint("RIGHT", toolbar, "RIGHT", -106, 0)
    simulate:SetMotionScriptsWhileDisabled(true)
    simulate:HookScript("OnEnter", SimulateEnter)
    simulate:HookScript("OnLeave", ChipLeave)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(simulate, P.Meta(PAGE, ID, "preview.simulate", "action", SECTION), "Simulate", "button")
    end
    ui.simulate = simulate
end

local function BuildStrip(ui, body)
    ui.strip = CreateFrame("Frame", nil, body)
    ui.strip:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -48)
    if ui.width < 600 then
        ui.chips = {}
        ui.strip:SetSize(ui.width, 48)
        local function Choices()
            local rows = {}
            for _, info in ipairs(SLOTS) do
                if Page.Listed(info.key) then rows[#rows + 1] = { value = info.key, text = Page.BarName(info.key) } end
            end
            return rows
        end
        ui.stripPicker = M.BindDropdownAt(ui.ctx, ui.strip, Tr("Selected bar"), 0, 0, Choices, ui.width - 96,
            function() return Page.selected end, Page.Select, P.Meta(PAGE, ID, "preview.selectedBar", "ephemeral", SECTION))
        ui.addChip = NewChip(ui, nil)
        ui.addChip.add = true
        ui.addChip:SetPoint("TOPRIGHT", ui.strip, "TOPRIGHT", 0, -22)
        ui.addChip:SetWidth(88)
        Page.ButtonText(ui.addChip, Tr("+ Add bar"))
        return
    end
    ui.strip:SetSize(ui.width, STRIP_ROW)
    ui.chips = {}
    for i = 1, #SLOTS do ui.chips[SLOTS[i].key] = NewChip(ui, SLOTS[i].key) end
    ui.addChip = NewChip(ui, nil)
    ui.addChip.add = true
end

-- The stage inside the canvas cancels the menu's scale; the message stands
-- in while nothing is drawn.
local function BuildCanvas(ui, body)
    local canvas = CreateFrame("Frame", nil, body)
    canvas:SetPoint("TOPLEFT", ui.strip, "BOTTOMLEFT", 0, -4)
    canvas:SetSize(ui.width, COMPACT - STRIP_ROW - 22)
    local background = canvas:CreateTexture(nil, "BACKGROUND", nil, -8)
    background:SetAllPoints(canvas)
    background:SetColorTexture(0.07, 0.09, 0.12, 0.97)
    local chrome = M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(canvas, "canvas", T) end
    local stage = CreateFrame("Frame", nil, canvas)
    if ui.zoom then
        P.PreviewCanvas.BindView(ui.zoom, canvas, { busy = function() return ui.drag and ui.drag.hit end })
        stage:SetSize(1, 1)
        stage:SetPoint("CENTER", canvas, "CENTER")
    else
        stage:SetAllPoints(canvas)
    end
    local message = T.Font(canvas, "GameFontHighlightSmall", "", T.colors.muted)
    message:SetPoint("CENTER", canvas, "CENTER", 0, 0)
    message:SetWidth(ui.width - 40)
    ui.stage, ui.canvas, ui.message = stage, canvas, message
end

-- The rim around the drawing opens the bar settings.
local function BuildHandle(ui)
    local canvas = ui.canvas
    local handle = CreateFrame("Button", nil, canvas)
    handle:SetFrameLevel((tonumber((canvas:GetFrameLevel())) or 0) + 30)
    handle:RegisterForClicks("LeftButtonUp")
    handle.hover = handle:CreateTexture(nil, "OVERLAY")
    handle.hover:SetAllPoints(handle)
    local r, g, b = Page.Accent()
    handle.hover:SetColorTexture(r, g, b, 0.14)
    handle.hover:Hide()
    handle._key, handle._color = "bar", { r, g, b }
    handle:Hide()
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(handle, P.Meta(PAGE, ID, "preview.bar", "action", SECTION), "Selected bar", "button")
    end
    ui.handle = handle
    handle:SetScript("OnEnter", function(self) HandleTip(self, true) end)
    handle:SetScript("OnLeave", function(self) HandleTip(self, false) end)
    handle:SetScript("OnHide", function(self) HandleTip(self, false) end)
    handle:SetScript("OnClick", function() if not P.Combat() then Page.FocusSection("basics") end end)
    if ui.zoom then ui.zoom.input:Button(handle) end
end

-- One line under the canvas: the hint, or the last note with its Undo.
local function BuildNoteLine(ui, body)
    local canvas = ui.canvas
    local line = T.Font(body, "GameFontDisableSmall", "", T.colors.muted)
    Page.SetRaw(line, Tr(TIP, true))
    line:SetPoint("TOPLEFT", canvas, "BOTTOMLEFT", 2, -4)
    line:SetPoint("TOPRIGHT", canvas, "BOTTOMRIGHT", -88, -4)
    line:SetJustifyH("LEFT")
    line:SetWordWrap(true)
    line:SetHeight(LINE)
    local undo = Page.Button(body, "Undo", 80, LINE, Page.RunUndo)
    undo:SetPoint("TOPRIGHT", canvas, "BOTTOMRIGHT", 0, -1)
    undo:Hide()
    ui.previewLine, ui.previewUndo = line, undo
    ui.PaintPreviewNote = function()
        if Page.note then
            Page.SetRaw(line, Page.note)
            if Page.noteError then line:SetTextColor(1, 0.4, 0.35) else line:SetTextColor(Page.TextColor()) end
        else
            local hint = ui.previewReflow and SIM_HINT or ui.screenEditor and LIVE_HINT or TIP
            Page.SetRaw(line, Page.CatalogUnavailable() or Page.SpellSearchHint() or Tr(hint, true))
            line:SetTextColor(Page.MutedColor())
        end
        if ui.workspace then
            line:SetShown(Page.note ~= nil or ui.previewReflow == true or not not (Page.CatalogUnavailable() or Page.SpellSearchHint()))
        end
        undo:SetShown(Page.undo ~= nil)
    end
end

-- Draws the selected bar through the runtime at its in-game size.
local PaintDropdown
local function Render(ui)
    local render, canvas, handle, message = S.CooldownManagerRenderPreview, ui.canvas, ui.handle, ui.message
    if not render then
        Page.SetRaw(message, Page.EditorBlocked() or Tr("The preview needs Cooldown Manager."))
        message:Show()
        handle:Hide()
        return nil
    end
    local scale = Page.Scale(_G.UIParent) / Page.Scale(canvas)
    if not ui.workspace and ui.stageScale ~= scale then
        ui.stageScale = scale
        ui.stage:SetScale(scale)
    end
    local cw, ch = tonumber(canvas:GetWidth()) or 0, tonumber(canvas:GetHeight()) or 0
    if ui.workspace and (cw < 40 or ch < 40) then
        local pw, ph = ui.previewW or 0, ui.previewH or 0
        if cw < 40 and pw > 12 then cw = pw - 12 end
        if ch < 40 and ph > 0 then ch = ph - (ui.canvasTop or 68) - (ui.canvasBottom or 94) end
    end
    local w = (cw > 0 and cw or ui.width) / scale
    local inset = ui.bottomInset or 0
    local h = ((ch > 0 and ch or 80) - inset) / scale
    -- Room for the + tile right of the drawing; both stay centered.
    local room = (PLUS + PLUS_GAP) / scale
    local dx, dy = 0, 0
    if ui.canShift then
        local direction = ui.emptyExample and 1 or -1
        dx, dy = direction * (P.Get(ID, Page.Key("emptyX")) or 0), direction * (P.Get(ID, Page.Key("emptyY")) or 0)
    end
    local availW, availH = max(40, w - 12 - room), max(20, h - 12)
    -- Redraw only the canvas. A hover must never activate the HUD editor or sync screen anchors.
    local draft = P.PreviewChoice(ID, ui.previewBody, PaintDropdown, ui)
    local state, focus, setting = Page.SampleState(ui, draft)
    local frame = render(ui.stage, Page.selected, availW, availH, Page.TargetContext(),
        draft and draft.key, draft and draft.config[draft.key], state == "rows")
    if frame then
        if ui.showAs and S.CooldownManagerPreviewState then S.CooldownManagerPreviewState(ui.stage, state, focus, ui.sampleStamp, setting) end
        if frame.cursorPadX then dx, dy = frame.cursorPadX, frame.cursorPadY end
        local own = tonumber((frame:GetScale())) or 1
        if ui.zoom then
            -- Fit can be smaller than the renderer's minimum scale.
            local fit = min(own, availW / max(1, frame:GetWidth() + math.abs(dx)), availH / max(1, frame:GetHeight() + math.abs(dy)))
            local factor = scale * ui.zoom:Scale(fit) / own
            if factor ~= ui.stageScale then
                ui.stageScale = factor
                ui.stage:SetScale(factor)
            end
            P.PreviewCanvas.Anchor(ui.zoom, ui.stage, "CENTER", ui.canvas, "CENTER", 0, 0, factor)
            ui.zoomBar:Refresh()
        end
        local y = inset / (2 * ui.stageScale)
        if handle.frame ~= frame or handle.room ~= room or handle.scale ~= own or handle.y ~= y or handle.dx ~= dx or handle.dy ~= dy then
            handle.room, handle.scale, handle.y, handle.dx, handle.dy = room, own, y, dx, dy
            PlacePreview(frame, ui.stage, -room / 2 + dx * own / 2, y + dy * own / 2, own)
        end
        if handle.frame ~= frame then
            handle.frame = frame
            handle:ClearAllPoints()
            handle:SetPoint("TOPLEFT", frame, "TOPLEFT", -RIM, RIM)
            handle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", RIM, -RIM)
        end
        handle:Show()
        P.PreviewInteraction.Outline(handle, true)
        message:Hide()
    else
        Page.SetRaw(message, Page.CatalogUnavailable() or Tr("Nothing to show on this bar yet."))
        message:Show()
        handle:Hide()
    end
    return frame
end
local function FitCanvas(ui, remeasure)
    local stripHeight = Page.PaintTargetPicker(ui) + PaintStrip(ui, ui.width, remeasure)
    local room = ui.compact and (ui.compactHeight - 46 - LINE - 8) or (EXPANDED - 84 - LINE - 8)
    local height = max(40, room - stripHeight)
    if ui.canvasHeight ~= height then
        ui.canvasHeight = height
        ui.canvas:SetHeight(height)
    end
end

local function Paint(ui)
    if not ui.previewBody:IsVisible() or P.Combat() then return end
    if ui.workspace and not ui.live then return end
    -- The layout on screen keeps the runtime's preview mode on (the module
    -- may have been switched on while the page is open).
    if ui.live then
        Page.Activate()
        Page.SyncScreenEditor(ui)
    end
    if ui.workspace then
        if Page.PaintColumn(ui) then return end
    else
        FitCanvas(ui)
    end
    return Page.PaintBar(ui)
end

local function SyncHits(ui, frame, dropdown)
    local reflow = frame and frame.reflowing == true
    if ui.previewReflow ~= reflow then
        ui.previewReflow = reflow
        ui.PaintPreviewNote()
    end
    local blocked, spec, name = true
    if frame and not frame.compacted and not reflow then
        blocked, spec, name = Page.EditorBlocked()
    end
    local editable = not blocked
    local data = editable and P.Get(ID, "spellsData")
    local plus = ui.plus
    -- A pooled holder can replace its keys in place, even at unchanged count.
    if dropdown and editable and plus.pvShown and plus.frame == frame and ui.kind == frame.kind
        and ui.hitCount == frame.count and ui.hitContent == frame.contentRevision and ui.hitSpec == spec
        and ui.hitData == data and ui.hitRevision == P.dataRevision then
        Page.RefitPreviewIcons(ui, frame)
    else
        PaintHits(ui, frame, editable, spec)
        ui.hitContent, ui.hitSpec, ui.hitData, ui.hitRevision = frame and frame.contentRevision, spec, data, P.dataRevision
    end
    if ui.workspace then ui.readyHolder = frame end
    FollowPopover(ui)
    return spec, name
end

function PaintDropdown(ui)
    SyncHits(ui, Render(ui), true)
end

-- Refit the current sample without reactivating the editor or restarting its inputs.
function Page.PaintBar(ui)
    local frame = Render(ui)
    if ui.showAs then Page.PaintShowAs(ui, frame) end
    local spec, name = SyncHits(ui, frame)
    if ui.workspace and ui.readyEditor then ui.readyEditor:Preview() end
    ui.handle:EnableMouse(true)
    ui.simulate:SetEnabled(not Page.ForeignSpec() and S.CooldownManagerSimulate ~= nil and Page.Running())
    ui.simulate:SetActive(Page.simulating == true)
    Page.SetRaw(ui.status, StatusText(spec, name))
end
local function ApplyCompact(body, compact)
    local ui = body._cdmUI
    ui.compact = compact == true
    Paint(ui)
end

local function BuildBody(section, ui)
    local body = CreateFrame("Frame", nil, section)
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 14, -40)
    body:SetPoint("TOPRIGHT", section, "TOPRIGHT", -14, -40)
    body:SetHeight(ui.compactHeight)
    body:SetClipsChildren(true)
    body._cdmUI, ui.previewBody = ui, body
    ui.host = Kit.NewHost(nil, { frame = body, paint = function() Paint(ui) end, activate = not ui.workspace and Page.Activate or nil,
        pools = { hit = function(_, index) return NewHit(ui, index) end },
        deactivate = function()
            DragCancel(ui.drag)
            Page.Deactivate(ui)
        end })
    if ui.workspace then
        Page.ColumnTools(ui, body)
    else
        Page.BuildTargetPicker(ui, body)
        BuildStrip(ui, body)
    end
    BuildCanvas(ui, body)
    BuildHandle(ui)
    BuildDrag(ui)
    BuildNoteLine(ui, body)
    ui.status = T.Font(body, "GameFontDisableSmall", "", T.colors.muted)
    ui.status:SetPoint("TOPLEFT", ui.canvas, "BOTTOMLEFT", 2, -(LINE + 4))
    ui.status:SetWidth(ui.width - 4)
    ui.status:SetJustifyH("LEFT")
    ui.status:SetWordWrap(true)
    ui.status:SetHeight(42)
    ui.PaintPreview = function() Paint(ui) end
    ui.PaintHitMarks = function(spells) PaintMarks(ui, nil, spells) end
    if not ui.workspace then P.MenuWorkspace.TrackZoomLayout(body, function()
        if body:IsVisible() and not P.Combat() then FitCanvas(ui, true) end
    end) end
    body.ApplyCompactPreviewPresentation = ApplyCompact
    body:SetScript("OnHide", function()
        if ui.targets then ui.targets:Hide() end
        ui.host:Deactivate()
    end)
    return body
end

local function Tips(ui)
    -- Tooltip lines, translated once: hovering allocates nothing.
    ui.tips = { hint = Tr(TIP, true) .. "\n" .. Tr("Right-click: copy or paste settings, duplicate, delete"), unlearned = Tr("Not learned right now."), sampleTitle = Tr("Sample icon"),
        sample = Tr("This bar has no spells yet. Click to add some."), plusTitle = Tr("Add spells"),
        plus = Tr("Pick cooldowns, buffs, trinkets or custom IDs for this bar.") }
end

function Page.BuildColumn(ui, column)
    ui.workspace, ui.sections = true, {}
    ui.width, ui.compactHeight = 340, 480
    Tips(ui)
    local wrapper = CreateFrame("Frame", nil, column)
    BuildToolbar(ui, wrapper)
    local body = BuildBody(wrapper, ui)
    body:ClearAllPoints()
    body:SetAllPoints(wrapper)
    Page.BindUndo(ui.previewUndo)
    ui.PaintNote = ui.PaintPreviewNote
    ui.PaintNote()
    ui.canvas:ClearAllPoints()
    ui.canvas:SetClipsChildren(true)
    ui.canvas:SetPoint("TOPLEFT", body, "TOPLEFT", 6, -68)
    ui.canvas:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -6, 94)
    Page.BuildShowAs(ui)
    local function Resize()
        if not ui.live or ui.cdmChanging or not body:IsVisible() or P.Combat() then return end
        if Page.PreviewSizeChanged(ui) then Paint(ui) end
    end
    wrapper:HookScript("OnSizeChanged", Resize)
    body:HookScript("OnSizeChanged", Resize)
    ui.canvas:HookScript("OnSizeChanged", Resize)
    return { frame = wrapper, canvas = ui.canvas, stage = ui.stage }
end

function Page.BuildPreview(ctx, b, ui)
    ui.ctx = ctx
    local narrow = (ctx.width or b.width or 720) < 640
    ui.compactHeight = narrow and 352 or COMPACT
    local section, toolbar, record = W.FixedPreviewSection(ctx, b, { title = Tr("Bar preview"), height = ui.compactHeight + 48, gap = 8 })
    if not section then return end
    HM.SetFixedPreviewCompactHeight(section, ui.compactHeight + 48)
    if record then record.fixedHeight = ui.compactHeight + 48 end
    ui.width, ui.compact = max(260, (HM.GetSectionWidth(section) or b.width or 720) - 28), true
    Tips(ui)
    BuildToolbar(ui, toolbar)
    local body = BuildBody(section, ui)
    body:ApplyCompactPreviewPresentation(true)
    ui.PaintPreviewNote()
    local expander = W.AttachFixedPreviewExpander(section, toolbar, body, {
        pageKey = ctx.key,
        wrapper = ctx.wrapper,
        compactHeight = ui.compactHeight,
        compactTop = -40,
        expandedHeight = EXPANDED,
        expandedTop = -40,
        expandedSectionHeight = 40 + EXPANDED + 8,
        onStateChanged = ui.PaintPreview,
    })
    if expander then
        -- Menu2 widens this button for "Compact Preview"; anchors follow it.
        ui.simulate:ClearAllPoints()
        ui.simulate:SetPoint("RIGHT", expander.button, "LEFT", -6, 0)
    end
    if record then
        if HM.EditorShell and HM.EditorShell.DockLayout then HM.EditorShell.DockLayout(toolbar, record, ui.simulate) end
        record.onActivate = function()
            -- Menu2 may show a cached layout without building it again: the
            -- layout being shown takes over the page state.
            Page.ui = ui
            ui.live = true
            if ui.grid then ui.grid.valid = false end
            ui.host:Activate()
            if expander and M.ShouldExpandFixedPreview and M.ShouldExpandFixedPreview(true) then
                expander:Open("SUITE_COOLDOWN_MANAGER_PREVIEW_ACTIVE")
            end
            ui.host:Paint("activate")
            -- The runtime may have loaded just now: repaint tiles and gates.
            P.Refresh()
            if Page.pendingFocus and Page.FocusSection(Page.pendingFocus) then Page.pendingFocus = nil end
        end
    end
    M.TrackRefresh(ctx, ui.PaintPreview)
end
