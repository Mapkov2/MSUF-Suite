local _, P = ...
-- The Buff Reminders preview in the editor shell's preview column (pattern v2): the shared toolbar below (what
-- you see: something missing or a ready check, and the class sample), the real icon row below it (the module's own
-- renderer, S.BuffRemindersDrawPreview) with the name of each reminder under its icon, and under it the exact size and
-- place fields of the selected part (BuffRemindersFields.lua). A click on an icon picks its tile; the picked tile's
-- icon carries its name above. Nothing runs per frame: the sample repaints on setting writes, the toolbar and the
-- events of the bags, spells and group.
local S, M, T, Tr = P.S, P.M, P.T, P.Tr
local ID, ADDON = "buffReminders", "MSUF_Suite_BuffReminders"
local INSET, BELOW, VIEW_H, NAME_ROOM, MAX_H = P.PreviewToolbar.INSET, 8, 76, 40, 180
local VIEWS = { { id = "missing", label = "Something missing" }, { id = "ready", label = "Ready check" } }
local loadFailure
local Pane = {}
P.BuffRemindersPreview = Pane

local function Module() return P.EditorRegistry.Module(ID) end

-- The LoD addon registers its renderer without enabling the module. Its ordinary menu buttons never cast spells
-- or borrow the secure live host.
local function EnsureRuntime()
    if S.BuffRemindersDrawPreview then return true end
    if loadFailure or P.Combat() then return false end
    local loaded, reason = C_AddOns.LoadAddOn(ADDON)
    if not S.BuffRemindersDrawPreview then
        loadFailure = P.Suite.Client.LoadReasonText(reason or loaded, Tr("not installed"))
    end
    return S.BuffRemindersDrawPreview ~= nil
end

local EVENTS = { "BAG_UPDATE_DELAYED", "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ITEM_DATA_LOAD_RESULT",
    "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP" }

local function BindPreviewEvents(viewport, stage, Activate, Changed)
    viewport:SetScript("OnShow", Activate)
    viewport:SetScript("OnHide", function()
        viewport:UnregisterAllEvents()
        if S.BuffRemindersWatchScale then S.BuffRemindersWatchScale(viewport, nil) end
        if S.BuffRemindersReleasePreview then S.BuffRemindersReleasePreview(stage) end
    end)
    viewport:SetScript("OnEvent", Changed)
end

------------------------------------------------------------------ icon -> tile
-- The player's own spells and items as a lookup ("spell:1459"); a repaint reads the lists once, not once per icon.
local function OwnSet()
    local own = {}
    for _, entry in ipairs(P.ReminderEditor.Entries(P.S.Config(ID))) do own[entry.kind .. ":" .. tostring(entry.id)] = true end
    return own
end

function Pane.PartOf(entry, own)
    if not entry then return nil end
    if entry.poison then return "autoRoguePoisons" end
    if entry.notice == "camp" then return "campfireBuff" end
    local forever = P.Suite.Client.isForever == true
    if entry.restock then return "restockNotice" end -- the gray reminder of an empty stack
    if entry.option then return entry.option end -- the switch that asked for it
    if entry.kind == "food" then return forever and "foreverWellFed" or "autoFood" end
    if entry.notice == true then return "otherClassBuffs" end
    if entry.group == true then return "groupBuff" end
    if entry.kind == "weapon" then
        return forever and (entry.enchantLayer == "imbue" and "foreverWeaponImbues" or "foreverWeaponItems") or "autoWeapon"
    end
    if (own or OwnSet())[entry.kind .. ":" .. tostring(entry.id)] then return "ownReminders" end
    local reminder = entry.kind == "spell" and P.BuffRemindersTiles.ClassReminderOf(entry.id)
    if reminder then return reminder end
    if entry.category == "class" then return "classBuff" end
end

-- A click picks the icon's reminder; on the tab Icons and place it picks the look of the icons (or their count).
local function Click(view, button)
    if P.Combat() then return end
    local mod = Module()
    local tab = mod.adapter.HomesTab(view.shell)
    local key = Pane.PartOf(button and button.entry)
    if tab == "reminders" and button.overviewShown then key = "otherClassBuffs" end
    if key and mod.registry.Part(key) and tab ~= "icons" then
        mod.nav.SelectPart(key, { view = true })
        return
    end
    local part = P.PreviewInteraction.UnderGlyph(button.count) and "count" or "icons"
    mod.nav.SelectPart(part, { view = true })
end
Pane.Click = Click

------------------------------------------------------------------ names under the icons
local function NameOf(button, own)
    local mod, key = Module(), Pane.PartOf(button.entry, own)
    local part = key and mod.registry.Part(key)
    if part then return Tr(mod.registry.Label(part, "all") or part.label) end
    return (P.ReminderEditor.Identity(button.entry))
end

-- One name under each shown icon; the picked tile's icon gets a frame and its name above.
local function PaintNames(view)
    local accent = T.colors.accent or T.colors.text
    local own = OwnSet()
    for _, button in ipairs(view.buttons()) do
        local label = button.msufName
        if not label then
            view.zoom.input:Button(button)
            label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOP", button, "BOTTOM", 0, -2)
            label:SetWidth(96)
            label:SetMaxLines(2)
            button.msufName = label
            button.msufPick = button:CreateTexture(nil, "OVERLAY")
            button.msufPick:SetColorTexture(accent[1], accent[2], accent[3], 0.35)
            button.msufPick:SetAllPoints(button)
            button.msufTitle = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            button.msufTitle:SetPoint("BOTTOM", button, "TOP", 0, 2)
            button.msufTitle:SetTextColor(accent[1], accent[2], accent[3])
        end
        local shown = button:IsShown() and button.entry ~= nil
        label:SetShown(shown)
        local picked = shown and view.selected ~= nil and Pane.PartOf(button.entry, own) == view.selected
        button.msufPick:SetShown(picked == true)
        button.msufTitle:SetShown(picked == true)
        if shown then
            label:SetWidth(math.max(32, button:GetWidth()))
            label:SetText(P.ReminderEditor.Identity(button.entry) or NameOf(button, own))
        end
        if picked then button.msufTitle:SetText(NameOf(button, own)) end
    end
end

------------------------------------------------------------------ ready check sample
local function ReadyText()
    local lines = {}
    local function Add(key, text) if P.Get(ID, key) == true then lines[#lines + 1] = Tr(text) end end
    Add("readyCheckIssues", "Missing: Flask, Food, Weapon oil")
    Add("readyCheckRaidBuffNames", "Nobody has: Arcane Intellect")
    if P.Get(ID, "readyCheckMana") == true then
        lines[#lines + 1] = Tr("Healer mana below %d%%"):format(P.Get(ID, "readyCheckManaPercent") or 0)
    end
    if #lines == 0 then lines[1] = Tr("The ready check says nothing: all its reminders are off.") end
    return table.concat(lines, "\n")
end

------------------------------------------------------------------ pane
-- A zoomed empty cell can extend past the fields. Only move the message up as far as needed.
local function PlaceStatus(view)
    if not view.fieldHeight or not view.statusHeight then return end
    local bottom = view.captionY + view.caption:GetStringHeight() + view.fieldGap + view.fieldHeight
    local y = math.max(-view.statusHeight / 2 - BELOW - NAME_ROOM / 2,
        bottom + BELOW + view.status:GetStringHeight() - view.frame:GetHeight() / 2)
    if view.statusY == y then return end
    view.statusY = y
    view.status:ClearAllPoints()
    view.status:SetPoint("TOPLEFT", view.frame, "LEFT", INSET, y)
end

local function Reflow(view)
    view.hint:ClearAllPoints()
    view.hint:SetPoint("TOPLEFT", view.frame, "TOPLEFT", INSET, -view.top)
    view.viewport:ClearAllPoints()
    P.PreviewCanvas.Anchor(view.zoom, view.viewport, "CENTER", view.frame, "CENTER", 0, 0)
    view.ready:ClearAllPoints()
    view.ready:SetPoint("TOPLEFT", view.frame, "TOPLEFT", INSET, -(view.top + 22))
end

local function Width(view) return math.max(120, math.floor((view.frame:GetWidth() or 0) - 2 * INSET)) end

local function ShowFields(view)
    local height = P.BuffRemindersFields.Show(view, Width(view))
    if view.fieldHeight == height then return end
    view.fieldHeight = height
    PlaceStatus(view)
end

local function Refresh(view)
    local viewport, stage = view.viewport, view.stage
    local ready = view.mode == "ready"
    viewport:SetShown(not ready)
    view.ready:SetShown(ready)
    view.hint:SetShown(not ready)
    view.status:SetShown(not ready)
    if ready then
        view.statusHeight = nil
        if EnsureRuntime() then
            local config = P.PreviewConfig(ID, view.frame, Refresh, view)
            S.BuffRemindersStyleNote(view.ready, GameFontNormalLarge, config, "readyCheck")
        end
        view.ready:SetText(ReadyText())
        view.caption:SetText("The ready check lists what is missing before the pull.")
        return
    end
    if not viewport:IsVisible() then return end
    local width = Width(view)
    local config = P.PreviewConfig(ID, viewport, Refresh, view)
    local changed = P.PreviewCanvas.Changed(view.settings, config, P.catalog[ID].rules)
    local nativeScale = UIParent:GetEffectiveScale() / viewport:GetEffectiveScale()
    if not view.dirty and not changed and view.scale == nativeScale and view.laidWidth == width then
        PaintNames(view)
        return
    end
    view.scale, view.laidWidth = nativeScale, width
    local height = VIEW_H
    local count = 0
    if EnsureRuntime() then
        local w, h
        w, h, count = S.BuffRemindersDrawPreview(stage, config, view.dirty, function(button) Click(view, button) end,
            view.class, width / nativeScale)
        if S.BuffRemindersWatchScale then S.BuffRemindersWatchScale(viewport, function() view.dirty = true Refresh(view) end) end
        view.dirty = false
        -- Match the live UIParent size despite the menu's own scale. Only a row wider than the panel is fitted; its
        -- scale stays explicit.
        local fit = view.zoom:Scale(math.min(1, width / (w * nativeScale)))
        stage:SetScale(nativeScale * fit)
        height = math.max(38, h * nativeScale * fit)
        if not view.zoom.selected then height = math.min(MAX_H, height) end
        viewport:SetClipsChildren(false)
        viewport:SetWidth(math.max(1, w * nativeScale * fit))
        view.status:SetText(count == 0 and "No reminder icons to preview for this character." or "")
        view.caption:SetText(view.class and "Class samples keep your saved reminders unchanged."
            or "Click the icon to use it while something is missing.")
    else
        viewport:SetWidth(width)
        stage:SetWidth(width)
        P.SetTranslatedText(view.status, loadFailure and Tr("Cannot load %s: %s"):format(Tr("Buff Reminders"), loadFailure)
            or Tr("Preview is available outside combat."))
    end
    viewport:SetHeight(height)
    -- The empty row can be just one icon wide. Keep the message inside the column even when panning.
    if count ~= 0 then
        view.statusHeight = nil
    elseif view.statusWidth ~= width or view.statusHeight ~= height then
        if view.statusWidth ~= width then
            view.statusWidth = width
            view.status:SetWidth(width)
        end
        view.statusHeight = height
        PlaceStatus(view)
    end
    PaintNames(view)
end

local function PlaceCaption(view, height)
    local y = INSET + height + P.PreviewToolbar.BELOW + (view.stackedTools and 28 or 0)
    view.captionY = y
    view.caption:ClearAllPoints()
    view.caption:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", INSET, y)
    Reflow(view)
    PlaceStatus(view)
end

local function LayoutBar(view, resizedWidth)
    local width = resizedWidth or Width(view)
    local room = width - view.showMe:GetStringWidth() - view.snap.snapWidth - 14
    local stacked = room < 120
    local moved = stacked ~= view.stackedTools
    if moved then
        view.stackedTools = stacked
        view.toolbar:ClearAllPoints()
        if stacked then view.toolbar:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", INSET, INSET + 28)
        else view.toolbar:SetPoint("BOTTOMLEFT", view.showMe, "BOTTOMRIGHT", 8, -4) end
    end
    local available = stacked and width or math.floor(room)
    -- Font changes can resize the scene labels even when the remaining space stays the same.
    if resizedWidth and not moved and available == view.toolbar.rowWidth then return end
    local old = view.toolbar.rowHeight
    local height = view.toolbar:Layout(available)
    -- onHeight already placed both texts when the toolbar changed height.
    if height ~= old then return end
    if moved then
        PlaceCaption(view, height)
    elseif not resizedWidth then
        -- A font change can wrap either paragraph without moving the toolbar.
        PlaceStatus(view)
    end
end

local function BuildBar(view)
    local classes = {}
    for _, choice in ipairs(P.PreviewClasses.Choices()) do
        if choice.value ~= "" then classes[#classes + 1] = { id = choice.value, label = choice.text } end
    end
    view.zoom = P.PreviewToolbar.NewZoom(function()
        view.dirty = true
        Refresh(view)
        view.zoomBar:Refresh()
    end)
    local help = "Click a reminder to edit its settings."
    table.insert(view.zoom.actions, { id = "help", label = "?", tip = help, run = function()
        if not P.Combat() then view.hint:SetText(help) end
    end })
    view.zoomBar = P.PreviewToolbar.New(view.frame, { actions = view.zoom.actions })
    view.zoomBar:SetPoint("TOPRIGHT", view.frame, "TOPRIGHT", -INSET, -INSET)
    view.snap = P.PreviewSnap.Button(view.frame, 84)
    view.snap:SetPoint("BOTTOMRIGHT", view.frame, "BOTTOMRIGHT", -INSET, INSET)
    view.toolbar = P.PreviewToolbar.New(view.frame, {
        trackZoom = not T.MeasureButtonWidth,
        -- Without Snap measurement the toolbar owns font, zoom and show changes.
        onZoomLayout = not T.MeasureButtonWidth and function(bar)
            if bar:IsVisible() then LayoutBar(view) end
        end,
        views = VIEWS, view = function() return view.mode end,
        setView = function(id)
            view.mode = id
            Refresh(view)
            -- Settle the selection on the relaid button before the next scene click.
            view.toolbar:Refresh()
            P.W.RefreshSelectionMotion(view.toolbar, true)
        end,
        sample = { label = "Class", items = classes, get = function() return view.class and view.class[1] or nil end,
            set = function(id)
                view.class = id and P.PreviewClasses.Sample(id) or nil
                view.shell.previewClass = view.class
                view.dirty = true
                Refresh(view)
            end, state = function() return view.mode == "missing", "Class samples apply to missing reminders." end },
        onHeight = function(height) PlaceCaption(view, height) end,
    })
    view.showMe = T.Font(view.frame, "GameFontHighlightSmall", "Show me", T.colors.text)
    view.showMe:SetPoint("BOTTOMLEFT", view.frame, "BOTTOMLEFT", INSET, INSET + 4)
    view.snap.layoutSnap = function() LayoutBar(view) end
    view.toolbar:SetPoint("BOTTOMLEFT", view.showMe, "BOTTOMRIGHT", 8, -4)
    view.stackedTools = false
    view.toolbar:Refresh() -- which views and samples show (the row lays out when the frame has its size)
end

-- The shell's preview column (EditorShell.Attach spec.preview).
function Pane.New(shell, parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetClipsChildren(true)
    P.LookPage.Stone(frame)
    local view = { shell = shell, ctx = shell.ctx, frame = frame, top = INSET, mode = "missing", dirty = true, settings = {} }
    view.hint = P.Text(frame, "Click a reminder to change it", INSET, -INSET, 360, T.colors.text, T.EditorRole("editorSection"))
    local viewport = CreateFrame("ScrollFrame", nil, frame, "ScrollFrameTemplate")
    viewport.ScrollBar:SetHideIfUnscrollable(true)
    viewport:SetSize(400, VIEW_H)
    local stage = CreateFrame("Frame", nil, viewport)
    stage:SetSize(400, VIEW_H)
    viewport:SetScrollChild(stage)
    view.viewport, view.stage = viewport, stage
    view.status = P.Text(frame, "", INSET, -INSET, 400, T.colors.muted)
    view.caption = P.Text(frame, "", INSET, -INSET, 400, T.colors.muted)
    view.ready = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    view.ready:SetJustifyH("LEFT")
    view.ready:SetWidth(400)
    view.caption:ClearAllPoints()
    view.caption:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", INSET, INSET)
    view.buttons = function() return stage.buffReminderPreview and stage.buffReminderPreview.view.buttons or {} end
    function view:Select(partKey)
        self.selected = partKey
        if self.frame:IsVisible() then PaintNames(self) end
    end
    function view:Refresh() Refresh(self) end
    -- The exact size and place fields of the selected part (BuffRemindersFields.lua) over the caption.
    view.fields = P.BuffRemindersFields.New(shell.ctx, frame, view.caption)
    view.captionY, view.fieldHeight, view.fieldGap = INSET, 0, select(5, view.fields:GetPoint())
    view.ShowFields = ShowFields
    BuildBar(view)
    local scroll = viewport:GetScript("OnMouseWheel")
    local input = P.PreviewCanvas.BindView(view.zoom, frame, {
        busy = function() return view.mode == "ready" end,
        scroll = scroll and function(delta) scroll(viewport, delta) end,
    })
    input:Surface(viewport, true)
    Reflow(view)
    local function Activate()
        view.dirty = true
        for _, event in ipairs(EVENTS) do viewport:RegisterEvent(event) end
        Refresh(view)
    end
    BindPreviewEvents(viewport, stage, Activate, function(_, event, itemID, success)
        if event == "ITEM_DATA_LOAD_RESULT" then
            if not P.Suite.Public(itemID) then return end
            local state = stage.buffReminderPreview
            if state and state.stock.pendingPotion == itemID then state.stock.pendingPotion = nil end
            -- A failed load must not rebuild the sample and request the item again.
            if not P.Suite.Public(success) or success ~= true then return end
        end
        view.dirty = true
        Refresh(view)
    end)
    frame:SetScript("OnSizeChanged", function()
        view.fieldHeight = nil -- ShowFields positions the message once the toolbar and fields have settled.
        local width = Width(view)
        view.top = width < 540 and INSET + view.zoomBar:Layout(width) + 6 or INSET
        if width >= 540 then view.zoomBar:Layout(width - 260) end
        Reflow(view)
        LayoutBar(view, width)
        Refresh(view)
        view:ShowFields()
    end)
    M.TrackRefresh(shell.ctx, function() Refresh(view) end)
    P.BuffRemindersAdapter.preview = view
    frame:HookScript("OnShow", function() P.BuffRemindersAdapter.preview = view end)
    if viewport:IsVisible() then Activate() end
    return view
end
