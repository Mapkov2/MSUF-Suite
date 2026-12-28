local _, P = ...
-- The Tooltips page's first tab (All tooltips): the look cards, "Where do they appear?" and the wide "For all
-- tooltips" button (Menu/LookPage.lua), beside a preview of four tooltip kinds; a click on one opens that kind's
-- tab. The wide button shows the settings every tooltip shares (the All tooltips homes) on the same tab; a click on
-- the tab, or any jump into the editor, follows. Looks write the tooltip card's look fields (theme.tooltipLayout
-- without the unit bars, the fields Tooltip layout preset rewrites): a preset card through the preset row's own
-- write (ItemTooltipCard.SetPreset, one undo step), Current look and Blizzard as the module's tooltipLayout setting.
-- Blizzard is the tooltip layout of the Suite's MSUF Blizzard setup preset, built once through the preset reader.
local Kit, Keys = P.SkinPageKit, P.TooltipsKeys
local Pictures = P.TooltipsLookPictures
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local ID, LOOK, NIL, TABLE = "tooltipAppearance", "look.", "\2", "\1"
local Looks = {}
P.TooltipsLooks = Looks
-- Card key -> the Tooltip layout preset it picks.
local PRESETS = { default = "compact", detailed = "detailed", minimal = "minimal", dense = "dense" }
local KINDS = { { "item", "Items" }, { "spell", "Spells" }, { "unit", "Units" }, { "creature", "Enemies" } }

------------------------------------------------------------------ values
local function Raw()
    local layout = P.Get(ID, "tooltipLayout")
    return type(layout) == "table" and layout or {}
end

-- Look values compare as plain values: a color is one string, a missing field NIL.
local function Encode(value)
    if value == nil then return NIL end
    if type(value) ~= "table" then return value end
    local parts = {}
    for index, channel in ipairs(value) do parts[index] = ("%.17g"):format(channel) end
    return TABLE .. table.concat(parts, ",")
end

local function Decode(value)
    if value == NIL then return nil end
    if type(value) ~= "string" or value:sub(1, 1) ~= TABLE then return value end
    local color = {}
    for channel in value:sub(2):gmatch("[^,]+") do color[#color + 1] = tonumber(channel) end
    return color
end

-- Every look field: the card's fields without the unit bars (a look never turns a bar on or off); unitStyle is the
-- Units kind's style, which the presets rewrite with the other kinds' styles.
local fields
local function Fields()
    if fields then return fields end
    fields = {}
    for field in pairs(P.Suite.TooltipAppearance.defaults.tooltipLayout) do
        if field == "unitStyle" or not field:find("^unit") then fields[#fields + 1] = LOOK .. field end
    end
    table.sort(fields)
    return fields
end

local function Get(key)
    local field = key:sub(1, #LOOK) == LOOK and key:sub(#LOOK + 1)
    if field then return Encode(Raw()[field]) end
    return Keys.Get(key)
end

-- The tooltip layout the Suite's MSUF Blizzard setup preset installs: the preset reader's setup step writes it
-- whole (Presets.SetupProfile), so no preset string is decoded for it.
local blizzard
local function BlizzardLayout()
    if not blizzard then
        local profile = P.Suite.Presets.SetupProfile({ suite = { modules = {} } }, "blizzard")
        blizzard = profile.suite.modules.tooltipAppearance.tooltipLayout
    end
    return blizzard
end

-- An untouched layout inherits Default without storing either preset field.
local function InheritedLook()
    local card = Keys.Card()
    if card and card.Preset() == PRESETS.default then return "default" end
end

local function Values(key)
    local preset = PRESETS[key]
    if preset then return { [LOOK .. "preset"] = preset, [LOOK .. "presetBase"] = preset } end
    local layout = key == "blizzard" and BlizzardLayout()
    if not layout then return nil end
    local values = {}
    for _, field in ipairs(Fields()) do values[field] = Encode(layout[field:sub(#LOOK + 1)]) end
    return values
end

-- A preset card: the Tooltip layout preset row's write. Current look, Blizzard: the module's layout setting with
-- the look fields replaced. A tile: its settings (TooltipsKeys). One undo step each.
local function Write(label, values, cardKey)
    if P.Combat() then return false end
    local card, skin = Keys.Card()
    if not card then return false end
    local preset = PRESETS[cardKey]
    if preset then
        return Kit.Change(skin, label, "theme.itemTooltipStyle", function() return card.SetPreset(preset, true, true) end) == true
    end
    if not cardKey then
        return P.WithHistory(label, "suite:tooltipAppearance.look", function() return Keys.Write(values) end,
            "provider:MSUF_Suite") == true
    end
    local layout = P.Suite.CopyValue(Raw())
    for key, value in pairs(values) do layout[key:sub(#LOOK + 1)] = Decode(value) end
    -- A chosen look must survive the one-time import of the old skin layout.
    return P.SetMany(ID, { tooltipLayout = layout, configured = true }, label) == true
end

------------------------------------------------------------------ pictures
-- The layout a card draws: a preset's own fields, else the card's values, else the saved layout (nil).
local function CardLayout(key, values)
    local preset = PRESETS[key]
    if preset then
        local card = Keys.Card()
        local layout = P.Suite.CopyValue(card and card.Presets[preset] or {})
        layout.preset, layout.presetBase = preset, preset
        return layout
    end
    if not values then return nil end
    local layout = {}
    for field, value in pairs(values) do layout[field:sub(#LOOK + 1)] = Decode(value) end
    return layout
end

local function PaintCard(card, frame, values) Pictures.Paint(frame, CardLayout(card.key, values), "item", card.key) end

-- "Where do they appear?": a screen with the tooltip where the choice puts it.
local SPOTS = { mouse = { .5, .45 }, corner = { .84, .82 }, thing = { .62, .45 }, blizzard = { .78, .62 } }
local function PaintPlace(item, frame)
    local drawn = frame.place
    if not drawn then
        drawn = { screen = frame:CreateTexture(nil, "BACKGROUND"), tip = frame:CreateTexture(nil, "ARTWORK"),
            mark = frame:CreateTexture(nil, "OVERLAY") }
        drawn.screen:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -4)
        drawn.screen:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 4)
        drawn.tip:SetSize(26, 14)
        drawn.mark:SetSize(12, 12)
        frame.place = drawn
    end
    local colors = P.T.colors
    local edge, accent = colors.borderSoft or colors.border, colors.accent
    drawn.screen:SetColorTexture(edge[1], edge[2], edge[3], .35)
    drawn.tip:SetColorTexture(accent[1], accent[2], accent[3], 1)
    local spot, width, height = SPOTS[item.key], frame:GetWidth() or 100, frame:GetHeight() or 50
    drawn.tip:ClearAllPoints()
    drawn.tip:SetPoint("CENTER", frame, "BOTTOMLEFT", width * spot[1], height * (1 - spot[2]))
    drawn.mark:ClearAllPoints()
    drawn.mark:SetShown(item.key ~= "blizzard")
    if item.key == "mouse" then
        drawn.mark:SetTexture("Interface\\CURSOR\\Point")
        drawn.mark:SetPoint("TOPRIGHT", drawn.tip, "BOTTOMLEFT", 4, 4)
    elseif item.key == "thing" then
        drawn.mark:SetColorTexture(.6, .6, .6, 1)
        drawn.mark:SetPoint("RIGHT", drawn.tip, "LEFT", -4, 0)
    else
        drawn.mark:SetTexture("Interface\\CURSOR\\UI-Cursor-Move")
        drawn.mark:SetPoint("CENTER", drawn.tip, "CENTER")
    end
end

-- Each place choice sets the general anchor (TooltipDetails.lua: 1 Blizzard's place, 2 the mouse, 3 the fixed corner
-- MSUF Edit Mode moves) and sends every source to it (Next to the thing: unit frames and buttons at their element);
-- the Suite places tooltips while Tooltip details and anchor is on.
local function PlaceValues(anchor, frames)
    local values = { ["tooltipDetails:anchor"] = anchor, ["tooltipDetails:worldUnitAnchor"] = 1,
        ["tooltipDetails:worldObjectAnchor"] = 1, ["tooltipDetails:unitFrameAnchor"] = frames,
        ["tooltipDetails:uiElementAnchor"] = frames }
    if anchor ~= 1 or frames ~= 1 then values["tooltipDetails:enabled"] = true end
    return values
end

local function PlaceRow()
    return { kind = "tiles", title = "Where do they appear?", columns = 4, height = 84, paint = PaintPlace,
        items = { { key = "mouse", name = "At the mouse", values = PlaceValues(2, 1) },
            { key = "corner", name = "In the corner", values = PlaceValues(3, 1) },
            { key = "thing", name = "Next to the thing", values = PlaceValues(1, 5) },
            { key = "blizzard", name = "Blizzard's place", values = PlaceValues(1, 1) } } }
end

------------------------------------------------------------------ the preview of the kinds
local function KindTip(overlay, index, kind, label)
    local T = P.T
    local holder = PixelLayoutRegion(CreateFrame("Button", nil, overlay.origin))
    holder:SetClipsChildren(true)
    holder:RegisterForClicks("LeftButtonUp")
    holder.label = T.Font(holder, "GameFontHighlightSmall", label, T.colors.text)
    holder:SetScript("OnClick", function()
        if not P.Combat() then P.HM.Navigate(P.EditorRegistry.Module(ID).adapter.SetScope, kind) end
    end)
    overlay.zoom.input:Button(holder)
    holder.kind, overlay.tips[index] = kind, holder
    return holder
end

local MAX_KIND_HEIGHT = 280
local function PlaceKinds(overlay, width, cellHeight, top, resize)
    if width < 40 then return end
    local cellWidth = (width - 36) / 2
    for index, holder in ipairs(overlay.tips) do
        local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", overlay.origin, "TOPLEFT", 12 + column * (cellWidth + 12), -(top + line * (cellHeight + 12)))
        if resize then holder:SetSize(cellWidth, cellHeight) end
    end
end

local function PaintKinds(overlay, measureTitle)
    if P.Combat() or not overlay:IsVisible() then return end
    local width, height = overlay:GetWidth() or 0, overlay:GetHeight() or 0
    local current = overlay.paintRevision == P.dataRevision and overlay.paintWidth == width and overlay.paintHeight == height
    if current and not measureTitle then return end
    local titleHeight = overlay.title:GetStringHeight()
    if P.Suite.IsSecret(titleHeight) then return end
    -- A taller title can move the rows while both cells remain at their height limit.
    local top = math.max(48, 18 + titleHeight + 8, height / 2 - MAX_KIND_HEIGHT)
    if current and overlay.paintTop == top then return end
    if not current then overlay.origin:SetSize(math.max(1, width), math.max(1, height)) end
    local cellHeight = math.max(1, math.min(MAX_KIND_HEIGHT, (height - top - 12 - 10) / 2))
    local resize = not current or overlay.paintCellHeight ~= cellHeight
    PlaceKinds(overlay, width, cellHeight, top, resize)
    overlay.paintTop = top
    if not resize then return end
    overlay.paintCellHeight = cellHeight
    for _, holder in ipairs(overlay.tips) do Pictures.Paint(holder, nil, holder.kind) end
    overlay.paintRevision, overlay.paintWidth, overlay.paintHeight = P.dataRevision, width, height
end

local FIT_MIN_WIDTH = 38
local function ResizeFit(overlay)
    if not overlay:IsVisible() then return end
    local fit = overlay.fit
    local width = P.MenuWorkspace.TabWidth(fit, FIT_MIN_WIDTH)
    if width ~= fit:GetWidth() then fit:SetWidth(width) end
end

local function LayoutTitle(overlay)
    ResizeFit(overlay)
    PaintKinds(overlay, true)
end

-- Covers the shell's preview column while the look tab shows (every Layout order keeps it in that column).
local function BindOverlay(overlay)
    overlay:SetClipsChildren(true)
    overlay.origin = CreateFrame("Frame", nil, overlay)
    P.PreviewCanvas.ZoomStage(overlay, overlay, overlay.origin)
end

local function KindTitle(overlay, firstButton)
    local T = P.T
    local title = T.Font(overlay, "GameFontNormal", "Click a tooltip to change only that kind", T.colors.title, T.EditorRole("editorSection"))
    title:SetPoint("TOPLEFT", overlay, "TOPLEFT", 16, -18)
    title:SetPoint("TOPRIGHT", firstButton, "TOPLEFT", -8, -6)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(true)
    title:SetNonSpaceWrap(true)
    return title
end

local function Overlay(ui)
    local T = P.T
    local overlay = PixelLayoutRegion(CreateFrame("Frame", nil, ui.previewColumn))
    overlay:SetAllPoints(ui.previewColumn)
    overlay:SetFrameLevel(ui.previewColumn:GetFrameLevel() + 30)
    overlay:EnableMouse(true)
    P.LookPage.Stone(overlay)
    local function Button(label, width, run, isFit)
        local button = T.Button(overlay, label, width, 24)
        if isFit then overlay.fit = P.PreviewCanvas.FitToolbarButton(button) else T.CenterButtonLabel(button) end
        P.HM.SkipHistoryCheckpoint(button)
        button:SetScript("OnClick", function()
            if overlay:IsVisible() and not P.Combat() then run(button) end
        end)
        return button
    end
    BindOverlay(overlay)
    overlay.help = Button("?", 26, function(button)
        P.ContextMenu(button, function(_, menu) menu:CreateTitle(P.Tr("Click a tooltip to change only that kind")) end)
    end)
    overlay.help:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -12, -12)
    local previous = overlay.help
    for _, index in ipairs({ 1, 4, 2 }) do
        local action = overlay.zoom.actions[index]
        local isFit = index == 1
        local button = Button(action.label, isFit and FIT_MIN_WIDTH or 26, action.run, isFit)
        button:SetPoint("RIGHT", previous, "LEFT", -5, 0)
        previous = button
    end
    overlay.title = KindTitle(overlay, previous)
    local function Caption()
        P.SetButtonText(overlay.snap, P.Tr(P.PreviewSnap.Enabled() and "Snap on" or "Snap off"))
    end
    overlay.snap = Button("Snap on", 84, function()
        P.PreviewSnap.SetEnabled(not P.PreviewSnap.Enabled())
        Caption()
    end)
    overlay.snap:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -12, 12)
    overlay.snap:SetScript("OnShow", Caption)
    local motion = P.PreviewMotion.New(overlay, { paused = function() return not overlay.playing end })
    overlay.animate = Button("Animate", 76, function(button)
        overlay.playing = not overlay.playing
        button:SetActive(overlay.playing)
        motion:Refresh()
    end)
    overlay.animate:SetPoint("RIGHT", overlay.snap, "LEFT", -6, 0)
    overlay.tips = {}
    for index, kind in ipairs(KINDS) do
        local holder = KindTip(overlay, index, kind[1], kind[2])
        motion:Group(index, P.PreviewMotion.Pulse(holder, .45, 1, .7 + index * .15))
    end
    local registry = P.Suite.TooltipAppearance.Engine().Registry
    local function OnMedia(self, domain)
        if domain ~= "tooltipMedia" or P.Combat() or not self:IsVisible() then return end
        self.paintRevision = nil
        PaintKinds(self)
    end
    overlay:SetScript("OnShow", function(self)
        registry.AddListener(self, OnMedia)
        self.paintRevision = nil
    end)
    P.MenuWorkspace.TrackZoomLayout(overlay, LayoutTitle)
    overlay:SetScript("OnHide", function(self) registry.RemoveListener(self) end)
    overlay:SetScript("OnSizeChanged", function(self) PaintKinds(self) end)
    overlay:Hide()
    return overlay
end

------------------------------------------------------------------ the tab
local function Spec(openShared)
    return { id = ID, page = "suite_tooltips", scope = "All tooltips", columns = 2, stone = true, cardHeight = 150,
        title = "Pick a look for all tooltips", caption = "How much they show and how tight they are.",
        looks = { { key = "default", name = "Default" }, { key = "detailed", name = "Detailed" },
            { key = "minimal", name = "Minimal" }, { key = "dense", name = "Dense" },
            { key = "blizzard", name = "Blizzard", note = "The game's own" } },
        keys = Fields, values = Values, get = Get, write = Write, inheritedLook = InheritedLook,
        paint = PaintCard, rows = { PlaceRow(), P.ShapeRow("tooltips") },
        wide = { title = "For all tooltips", caption = "font, colors, size, when hidden", click = openShared } }
end

-- Shows the look column (true) or the editor (false) on the All tooltips tab; the other tabs always show the editor,
-- and coming back to All tooltips shows the looks again. shared: open the shared settings (a preview element of All
-- tooltips was picked). paintFollows: the shell paints right after (a scope change).
local function Follow(state, scope, shared, paintFollows)
    if scope ~= "all" then state.shared = nil elseif shared then state.shared = true end
    local active = scope == "all" and not state.shared
    state.page:SetActive(active, paintFollows)
    -- The editor's preview (its grips and row buttons) sleeps under the looks: no click reaches it.
    if state.ui.preview then state.ui.preview.frame:SetShown(not active) end
    state.overlay:SetShown(active and state.ui.previewColumn:IsShown())
    if active then state.page:Refresh() end
end

-- Builds the tab for the shell `ui` (P.EditorShell.Attach's result). Returns the state the page keeps.
function Looks.Attach(ui, mod)
    local state = { ui = ui }
    local function OpenShared()
        state.shared = true
        Follow(state, P.EditorRegistry.Scope(mod))
    end
    state.page = P.LookPage.AttachShell(ui, Spec(OpenShared))
    state.overlay = Overlay(ui)
    state.page.OpenLooks = function()
        state.shared = nil
        Follow(state, "all")
    end
    -- Back to the looks: a click on the All tooltips tab while it shows the shared settings.
    local values = ui.headOpts and ui.headOpts.values or {}
    for index, button in ipairs(ui.selector and ui.selector.buttons or {}) do
        if values[index] and values[index].value == "all" then
            button:HookScript("OnClick", function()
                if state.shared and P.EditorRegistry.Scope(mod) == "all" then
                    P.HM.Navigate(state.page.OpenLooks)
                end
            end)
        end
    end
    -- Maximize and Restore keep a copy of the page each: the copy that shows is the one the tabs drive, on the tab
    -- that is current now.
    ui.body:HookScript("OnShow", function()
        P.TooltipsPage.looks = state
        Follow(state, P.EditorRegistry.Scope(mod))
    end)
    -- Any jump into the editor (a search hit, a link, the list) leaves the looks of the copy on screen.
    state.OpenShared = OpenShared
    if not mod.adapter.Expand then
        mod.adapter.Expand = function()
            local current = P.TooltipsPage.looks
            if current and current.page.active then current.OpenShared() end
        end
    end
    state.Follow = function(scope, shared, paintFollows) Follow(state, scope, shared, paintFollows) end
    state.Refresh = function()
        if not state.page.active then return end
        state.page:Refresh()
        PaintKinds(state.overlay)
    end
    Follow(state, P.EditorRegistry.Scope(mod))
    return state
end
