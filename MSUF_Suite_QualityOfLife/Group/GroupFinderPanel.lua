local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Filters, Rows = P.GroupFinderFilters, P.GroupFinderResultRows
-- The filter controls of the group finder panel. A change is stored at once,
-- in the profile and in Blizzard's saved filter. A click that moves the
-- server-side filter also searches (FilterControl); the score slider waits for
-- Search (Search shows that); client-side rules repaint the listings.
-- The panel draws every control itself in the module's palette; with the Skin
-- on they take its control shape (Panel.Shape) and keep their colours.
local Panel = { chips = {}, toggles = {}, rows = {}, controls = {}, texts = {}, dungeons = 0 }
P.GroupFinderPanel = Panel
-- One spacing grid (inset, gap, section gap, the gap to Blizzard's window,
-- content width, half and third columns, control and caption heights) and one
-- type scale (title, body, small). With eight dungeons and the statistics the
-- frame is as tall as Blizzard's window (PVEFrame, 428 in 12.1.7 and 12.2.0).
local G = { inset = 12, gap = 4, section = 10, outer = 8, width = 248, half = 122, third = 80, header = 32,
    chip = 18, button = 22, pill = 18, caption = 16, slider = 16, title = 13, body = 11, small = 10 }
Panel.GRID = G
local ID = "groupFinderTools"
-- The score line (caption, value, My score), the slider, difficulty, then the
-- two actions after a section gap.
local DIFFICULTY = G.pill + G.gap + G.slider + G.gap
local ACTIONS = DIFFICULTY + G.button + G.section
local LOWER = ACTIONS + G.button
local THUMB = 12
-- MSUF's own slider knob and dropdown chevron (the Suite installer and option pages use them).
local MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\"
local KNOB, CHEVRON = MEDIA .. "msuf_slider_thumb.tga", MEDIA .. "msuf_dropdown_chevron_down.tga"
local DELEGATE = "InsecureActionButtonTemplate"
-- The group's make-up first, then the two filters about me. server: the
-- switch can reach Blizzard's search. Icons: Blizzard's role glyphs and free
-- seat of its listing rows (LFGList.lua), the listing marks (Rows.ICONS) and
-- the class emblem.
local TOGGLES = {
    { key = "hasTank", title = "Has tank", tip = "Searches only for groups that already have a tank.", server = true,
        note = "Ignored while you sign up as a tank or your party already has one.", atlas = "groupfinder-icon-role-micro-tank" },
    { key = "hasHealer", title = "Has healer", tip = "Searches only for groups that already have a healer.", server = true,
        note = "Ignored while you sign up as a healer or your party already has one.", atlas = "groupfinder-icon-role-micro-heal" },
    { key = "battleRes", title = "Battle res", tip = "Dims groups without a battle res unless your party already brings one." },
    { key = "bloodlust", title = "Bloodlust", tip = "Dims groups without Bloodlust unless your party already brings it." },
    { key = "needsRole", title = "Room for me", atlas = "groupfinder-icon-emptyslot", server = true,
        tip = "Dims groups with no free seat for your roles or party; with one role ticked, the search skips them." },
    { key = "needsMyClass", title = "No other %s", tip = "Searches only for groups without another player of your class.", server = true },
}
-- Fill colour, fill alpha and label colour per control kind ("on": a selected
-- chip). The primary label is the one that contrasts more (PrimaryLabel).
local LOOK = { chip = { "border", .22, "muted" }, on = { "accent", .16, "text" }, button = { "border", .34, "text" },
    pill = { "border", .22, "text" }, primary = { "accent", .95 } }
-- Hover lifts a control with the text colour and press sinks it; on the
-- primary both move the fill away from its label.
local HOVER, PRIMARY_HOVER, PRESS = .08, .2, .3

local function Config() return S.instances[ID].config end
local function Rule(key) return S.catalog[ID].rules[key] end

-- A label; a token ("text", "muted") lets Panel.Paint colour it.
function Panel.Text(parent, size, token)
    local text = S.CreateFontString(parent, nil, "OVERLAY")
    S.SetFont(text, nil, size, "")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    Panel.texts[text] = token
    return text
end

-- Beside the panel, level with the hovered control: it never covers one.
local function Tip(self)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    Panel.hovered = self
    local frame = Panel.frame
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPLEFT", frame, "TOPRIGHT", G.outer,
        (self:GetTop() - frame:GetTop()) * frame:GetEffectiveScale() / GameTooltip:GetEffectiveScale())
    GameTooltip:SetText(self.tipTitle, 1, 1, 1)
    if self.tip then GameTooltip:AddLine(self.tip, 1, .82, 0, true) end
    if self.note then GameTooltip:AddLine(self.note, 1, .82, 0, true) end
    GameTooltip:Show()
end
function Panel.HideTip(widget)
    local owner = Panel.hovered
    if not owner or (widget and widget ~= owner) then return end
    Panel.hovered = nil
    NS.Safety.HideOwnedTooltip(owner)
end
function Panel.Tooltip(widget, title, tip, note)
    widget.tipTitle, widget.tip, widget.note = title, tip, note
    widget:SetScript("OnEnter", Tip)
    widget:SetScript("OnLeave", Panel.HideTip)
end

-- The four square frame lines of a chip, a list or the panel.
function Panel.Edges(owner)
    local edges = {}
    for i = 1, 4 do edges[i] = S.CreateTexture(owner, nil, "BORDER") end
    return edges
end

-- A flat button: a fill, a hover layer the client shows under the mouse, a
-- press layer it shows while the button is pushed, and a centred label. The
-- label sits on a child frame: the hover layer would cover it on the button.
function Panel.Control(parent, kind, height, onClick, template)
    local control = S.CreateFrame("Button", nil, parent, template)
    control:SetHeight(height)
    control.kind = kind
    control.fill = S.CreateTexture(control, nil, "BACKGROUND")
    control.fill:SetAllPoints(control)
    control.hover = S.CreateTexture(control, nil, "HIGHLIGHT")
    control.hover:SetAllPoints(control)
    control.press = S.CreateTexture(control, nil, "ARTWORK")
    control.press:SetAllPoints(control)
    control:SetPushedTexture(control.press)
    local face = S.CreateFrame("Frame", nil, control)
    face:SetAllPoints(control)
    control.label = Panel.Text(face, kind == "pill" and G.small or G.body)
    control.label:SetPoint("LEFT", 8, 0)
    control.label:SetPoint("RIGHT", -8, 0)
    control.label:SetJustifyH("CENTER")
    if onClick then control:SetScript("OnClick", onClick) end
    Panel.controls[#Panel.controls + 1] = control
    return control
end

-- Sizes a control to its label (labels differ per language); returns the width.
function Panel.Fit(control)
    local width = math.ceil(control.label:GetUnboundedStringWidth()) + 16
    control:SetWidth(width)
    return width
end

-- The action template's click, on release only, as Blizzard's buttons search.
local function Template(control, preClick, postClick)
    control:RegisterForClicks("LeftButtonUp")
    control:SetAttribute("useOnKeyDown", false)
    control:SetScript("PreClick", preClick)
    control:SetScript("PostClick", postClick)
end

-- A filter click stores the filter first. When that moved the saved
-- server-side filter away from the last search, the click hands Blizzard's
-- refresh button to the action template, so it searches as that button does:
-- calling the search from here would taint the panel. In combat it changes
-- nothing; PostClick takes the hand-off back.
local function Handoff(self)
    if NS.InCombat() then return end
    local config = Config()
    local before = Filters.Wanted(config)
    if self.commit(self) and Filters.Wanted(config) ~= before and Filters.Pending(config) then
        self:SetAttribute("type", "click")
        self:SetAttribute("clickbutton", LFGListFrame.SearchPanel.RefreshButton)
    end
end
local function Release(self)
    if self:GetAttribute("type") then
        self:SetAttribute("type", nil)
        self:SetAttribute("clickbutton", nil)
    end
    if self.after then self.after() end
end

-- A control whose change can reach the search; commit(control) stores it and
-- returns true once the profile and Blizzard's filter hold it.
local function FilterControl(parent, kind, height, commit)
    local control = Panel.Control(parent, kind, height, nil, DELEGATE)
    control.commit = commit
    Template(control, Handoff, Release)
    return control
end

local function Linear(v) return v <= .03928 and v / 12.92 or ((v + .055) / 1.055) ^ 2.4 end
-- Relative luminance plus the .05 of the contrast ratio.
local function Luminance(r, g, b) return .2126 * Linear(r) + .7152 * Linear(g) + .0722 * Linear(b) + .05 end

-- The accent fill over the panel takes the text or the background colour as
-- its label, whichever contrasts more; hover moves the fill away from it.
local function PrimaryLabel(style)
    local a, r, g, b = LOOK.primary[2], S.RGB(style.accent)
    local br, bg, bb = S.RGB(style.background)
    local fill = Luminance(r * a + br * (1 - a), g * a + bg * (1 - a), b * a + bb * (1 - a))
    if fill * fill > Luminance(S.RGB(style.text)) * Luminance(br, bg, bb) then return "background", "text" end
    return "text", "background"
end

-- A shaped control shows the Skin's white asset, so its colour goes on the
-- vertices; a square one keeps its colour texture.
local function Tint(control, region, hex, alpha)
    if not control.shape then return S.QoLColor(region, hex, alpha) end
    local r, g, b = S.RGB(hex)
    region:SetVertexColor(r, g, b, alpha)
end

local function PaintControl(control, style)
    local look = LOOK[control.selected and "on" or control.kind]
    local label, over, under, hover = look[3], "text", "background", HOVER
    if control.kind == "primary" then
        label, over = PrimaryLabel(style)
        under, hover = over, PRIMARY_HOVER
    end
    Tint(control, control.fill, style[look[1]], look[2])
    control.label:SetTextColor(S.RGB(style[label]))
    Tint(control, control.hover, style[over], hover)
    Tint(control, control.press, style[under], PRESS)
    if control.edges then
        local on = control.selected and 1 or 0
        S.PlaceEdges(control.edges, control, control.shape and 0 or on, S.RGB(style.accent))
        if control.ring then
            control.ring:SetVertexColor(S.RGB(style.accent))
            control.ring:SetShown(control.shape ~= nil and on == 1)
        end
    end
end

-- The difficulty list's backing: the panel colour inside a border line.
local function PaintList(style)
    local list = Panel.list
    Tint(list, list.fill, style.background, 1)
    local r, g, b = S.RGB(style.border)
    S.PlaceEdges(list.edges, list, list.shape and 0 or 1, r, g, b)
    list.ring:SetVertexColor(r, g, b)
    list.ring:SetShown(list.shape ~= nil)
end

-- Colours every control and label from the palette: a redraw paints, it builds nothing.
function Panel.Paint(style)
    Panel.style = style
    for _, control in ipairs(Panel.controls) do PaintControl(control, style) end
    for region, token in pairs(Panel.texts) do region:SetTextColor(S.RGB(style[token])) end
    PaintList(style)
    local bar = Panel.slider
    S.QoLColor(bar.track, style.border, .9)
    S.QoLColor(bar.fill, style.accent, 1)
    bar.thumb:SetVertexColor(S.RGB(style.accent))
    Panel.chevron:SetVertexColor(S.RGB(style.muted))
end

-- One shaped edge over its owner: a selected chip's frame, the panel's outline.
function Panel.Ring(owner)
    local ring = S.CreateTexture(owner, nil, "BORDER")
    ring:SetAllPoints(owner)
    return ring
end

-- Gives every control its control shape for its height (ShapeArt.ControlFor
-- of the target "groupFinder": a Square it follows keeps the Skin's control
-- shape, its own Square none), or its square look back, and repaints the ones that changed. Show and refresh call
-- it; a redraw only paints. The difficulty list takes a button's shape: a pill
-- as tall as the list would be a capsule.
function Panel.Shape(skin, style)
    local ControlFor = NS.ShapeArt.ControlFor
    for _, control in ipairs(Panel.controls) do
        local shape = ControlFor("groupFinder", control:GetHeight())
        if shape ~= control.shape then
            control.shape = shape
            skin.ShapeOwnedTexture(control.fill, shape)
            skin.ShapeOwnedTexture(control.hover, shape)
            skin.ShapeOwnedTexture(control.press, shape)
            if control.edges and shape then
                control.ring = control.ring or Panel.Ring(control)
                skin.ShapeOwnedTexture(control.ring, shape, true)
            end
            PaintControl(control, style)
        end
    end
    local list, shape = Panel.list, ControlFor("groupFinder", G.button)
    if shape == list.shape then return end
    list.shape = shape
    skin.ShapeOwnedTexture(list.fill, shape)
    skin.ShapeOwnedTexture(list.ring, shape, true)
    PaintList(style)
end

-- Stores a filter and saves Blizzard's; true once both hold it.
local function Commit(key, value)
    return S.Set(ID, key, value) == true and Filters.Apply()
end

-- A dungeon, group or difficulty filter: selected, it takes the accent tint
-- and frame. server: a filter control (its click is the commit).
local function Chip(parent, click, server)
    local chip = server and FilterControl(parent, "chip", G.chip, click) or Panel.Control(parent, "chip", G.chip, click)
    chip:SetWidth(G.half)
    chip.label:SetJustifyH("LEFT")
    chip.edges = Panel.Edges(chip)
    return chip
end

local function Icon(chip, spec, class)
    local atlas = spec.atlas or spec.key == "needsMyClass" and class and GetClassAtlas(class)
    local file = Rows.ICONS[spec.key]
    if not atlas and not file then return end
    chip.icon = S.CreateTexture(chip, nil, "ARTWORK")
    chip.icon:SetSize(14, 14)
    chip.icon:SetPoint("LEFT", 5, 0)
    if atlas then chip.icon:SetAtlas(atlas)
    else
        chip.icon:SetTexture(file)
        S.PrepareIconTexture(chip.icon, true)
    end
    chip.label:SetPoint("LEFT", 24, 0)
end

local function PickDungeon(chip) return Commit("activities", Filters.Toggle(Config().activities, chip.id)) end
local function Flip(chip) return Commit(chip.key, not Config()[chip.key]) end
local function FlipDeclined()
    if not NS.InCombat() then S.Set(ID, "hideDeclined", not Config().hideDeclined) end
end
local function PickDifficulty(row) return Commit("difficulty", row.index) end

-- The value beside the score caption and the filled part of the track.
local function ScoreLabel(bar, value)
    local rule, on = Rule("minimumRating"), value > 0
    Panel.score:SetText(on and math.floor(value) or S.Text("Off"))
    Panel.texts[Panel.score] = on and "text" or "muted"
    if Panel.style then Panel.score:SetTextColor(S.RGB(Panel.style[Panel.texts[Panel.score]])) end
    bar.fill:SetWidth(THUMB / 2 + (value - rule.min) / (rule.max - rule.min) * (bar.span - THUMB))
    bar.fill:SetShown(on)
end

local function CommitScore(bar)
    local step = Rule("minimumRating").step
    local value = math.floor(bar:GetValue() / step + .5) * step
    if value ~= Config().minimumRating then Commit("minimumRating", value) end
end

local function MyScore()
    local score, rule = C_ChallengeMode.GetOverallDungeonScore(), Rule("minimumRating")
    if not S.Finite(score) then return false end
    return Commit("minimumRating", math.min(math.max(math.floor(score / rule.step) * rule.step, rule.min), rule.max))
end

-- Reset filters: every switch off, every dungeon, no minimum score and the default difficulty.
local function Reset()
    local values = { activities = "", minimumRating = 0, difficulty = Rule("difficulty").default, hideDeclined = false }
    for _, spec in ipairs(TOGGLES) do values[spec.key] = false end
    return S.ResetKeys(ID, values) == true and Filters.Apply()
end

-- Search clicks Blizzard's own refresh button through the action button
-- template, after the filter is saved. A refused click leaves the panel as it
-- was; Blizzard's Search button still works.
local function PreClick(self)
    if NS.InCombat() then return end
    local target = Filters.Apply() and LFGListFrame.SearchPanel.RefreshButton or nil
    self:SetAttribute("type", target and "click" or nil)
    self:SetAttribute("clickbutton", target)
end

local function Slider(parent)
    local rule = Rule("minimumRating")
    local bar = S.CreateFrame("Slider", nil, parent)
    bar:SetOrientation("HORIZONTAL")
    bar:SetPoint("TOPLEFT", 0, -(G.pill + G.gap))
    bar:SetSize(G.width, G.slider)
    bar.span = G.width
    bar:SetMinMaxValues(rule.min, rule.max)
    bar:SetValueStep(rule.step)
    bar:SetObeyStepOnDrag(true)
    bar:EnableMouse(true)
    bar.track = S.CreateTexture(bar, nil, "BACKGROUND")
    bar.track:SetPoint("LEFT")
    bar.track:SetPoint("RIGHT")
    bar.track:SetHeight(4)
    bar.fill = S.CreateTexture(bar, nil, "ARTWORK")
    bar.fill:SetPoint("LEFT")
    bar.fill:SetHeight(4)
    bar.thumb = S.CreateTexture(bar, nil, "OVERLAY")
    bar.thumb:SetTexture(KNOB)
    bar.thumb:SetSize(THUMB, THUMB)
    bar:SetThumbTexture(bar.thumb)
    bar:SetScript("OnValueChanged", ScoreLabel)
    bar:SetScript("OnMouseUp", CommitScore)
    Panel.Tooltip(bar, S.Text("Minimum leader score"), S.Text("Searches only for groups whose leader has at least this Mythic+ score."))
    return bar
end

local function CloseList() Panel.list:Hide() end
local function ToggleList() Panel.list:SetShown(not Panel.list:IsShown()) end

-- The difficulties in a list that opens above its control, inside the panel.
-- A row is a filter control, so a pick searches; the list closes on a pick,
-- when the controls hide (Panel.Draw) and when the search panel does
-- (GroupFinderTools). It has no OnHide script: that would run inside
-- Blizzard's hide of the window and taint it.
local function Choices(lower, control)
    local choices = Rule("difficulty").choices
    local list = S.CreateFrame("Frame", nil, lower)
    list:SetFrameLevel(lower:GetFrameLevel() + 10)
    list:SetSize(G.width, #choices * G.chip + 2 * G.gap)
    list:SetPoint("BOTTOMLEFT", control, "TOPLEFT", 0, G.gap)
    list:EnableMouse(true)
    list:Hide()
    list.fill = S.CreateTexture(list, nil, "BACKGROUND")
    list.fill:SetAllPoints(list)
    list.ring, list.edges = Panel.Ring(list), Panel.Edges(list)
    for index, label in ipairs(choices) do
        local row = Chip(list, PickDifficulty, true)
        row.index, row.after = index, CloseList
        row:SetWidth(G.width - 2 * G.gap)
        row:SetPoint("TOPLEFT", G.gap, -G.gap - (index - 1) * G.chip)
        row.label:SetText(S.Text(label))
        Panel.rows[index] = row
    end
    Panel.list = list
end

-- Search is the one primary action; Reset filters sits beside it.
local function Actions(lower)
    local search = Panel.Control(lower, "primary", G.button, nil, DELEGATE)
    search:SetWidth(G.half)
    search:SetPoint("TOPLEFT", 0, -ACTIONS)
    Template(search, PreClick)
    Panel.Tooltip(search, S.Text("Search"), S.Text("Searches with these filters."))
    Panel.search = search
    local reset = FilterControl(lower, "button", G.button, Reset)
    reset:SetWidth(G.half)
    reset:SetPoint("TOPRIGHT", 0, -ACTIONS)
    reset.label:SetText(S.Text("Reset filters"))
    Panel.Tooltip(reset, S.Text("Reset filters"), S.Text("Clears every filter on this panel; the statistics stay."))
end

-- Leader score, difficulty and the actions: one block that moves down with
-- the dungeon rows. My score sits on the score line, so the slider spans the
-- full width.
local function Lower(body)
    local lower = S.CreateFrame("Frame", nil, body)
    lower:SetSize(G.width, LOWER)
    local mine = FilterControl(lower, "pill", G.pill, MyScore)
    mine.label:SetText(S.Text("My score"))
    Panel.Fit(mine)
    mine:SetPoint("TOPRIGHT")
    Panel.Tooltip(mine, S.Text("My score"), S.Text("Sets the minimum to your own Mythic+ score."))
    Panel.score = Panel.Text(lower, G.small)
    Panel.score:SetPoint("RIGHT", mine, "LEFT", -8, 0)
    Panel.score:SetJustifyH("RIGHT")
    local caption = Panel.Text(lower, G.small, "muted")
    caption:SetPoint("LEFT", lower, "TOPLEFT", 0, -G.pill / 2)
    caption:SetPoint("RIGHT", Panel.score, "LEFT", -8, 0)
    caption:SetText(S.Text("Minimum leader score"))
    Panel.slider = Slider(lower)
    local difficulty = Panel.Control(lower, "button", G.button, ToggleList)
    difficulty:SetPoint("TOPLEFT", 0, -DIFFICULTY)
    difficulty:SetWidth(G.width)
    difficulty.label:SetJustifyH("LEFT")
    difficulty.label:SetPoint("RIGHT", -24, 0)
    Panel.chevron = S.CreateTexture(difficulty, nil, "OVERLAY")
    Panel.chevron:SetTexture(CHEVRON)
    Panel.chevron:SetSize(12, 12)
    Panel.chevron:SetPoint("RIGHT", -8, 0)
    Panel.difficulty = difficulty
    Choices(lower, difficulty)
    Actions(lower)
    Panel.lower = lower
end

-- The group filters in the two columns of the grid; a label that does not
-- fit ends in an ellipsis and the tooltip carries it whole.
function Panel.Build(frame)
    Panel.frame = frame
    local body = S.CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", G.inset, -G.header)
    body:SetSize(G.width, 1)
    Panel.body = body
    Panel.dungeonCaption = Panel.Text(body, G.small, "muted")
    Panel.dungeonCaption:SetPoint("TOPLEFT")
    Panel.dungeonCaption:SetText(S.Text("Dungeons"))
    Panel.filterCaption = Panel.Text(body, G.small, "muted")
    Panel.filterCaption:SetText(S.Text("Group filters"))
    Panel.count = Panel.Text(body, G.small, "muted")
    Panel.count:SetJustifyH("RIGHT")
    local name, file = UnitClass("player")
    local class = S.PublicText(name)
    for i, spec in ipairs(TOGGLES) do
        local chip = Chip(body, Flip, spec.server)
        chip.key = spec.key
        local title = spec.key ~= "needsMyClass" and S.Text(spec.title)
            or class and S.Text(spec.title):format(class) or S.Text("No other player of my class")
        chip.label:SetText(title)
        Icon(chip, spec, S.PublicText(file))
        Panel.Tooltip(chip, title, S.Text(spec.tip), spec.note and S.Text(spec.note))
        Panel.toggles[i] = chip
    end
    local declined = Chip(body, FlipDeclined)
    declined:SetWidth(G.width)
    declined.label:SetText(S.Text("Hide declined groups"))
    Panel.Tooltip(declined, S.Text("Hide declined groups"),
        S.Text("Covers groups that declined your Mythic+ application in the last 15 minutes. Click a covered row to show it."))
    Panel.declined = declined
    Lower(body)
end

local function Place(widget, index, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", (index - 1) % 2 * (G.half + G.gap), y - math.floor((index - 1) / 2) * (G.chip + G.gap))
end
-- The height of a two-column chip grid.
local function Grid(count) return math.ceil(count / 2) * (G.chip + G.gap) - G.gap end

-- The offered dungeons, read once per search panel show and when a pick from
-- outside the panel has no chip yet: a chip gets its dungeon, name and tooltip
-- here, not on each draw.
function Panel.LoadDungeons(config)
    local list, chips = Filters.Dungeons(config.activities), Panel.chips
    for i, dungeon in ipairs(list) do
        local chip = chips[i] or Chip(Panel.body, PickDungeon, true)
        chips[i] = chip
        if chip == Panel.hovered and chip.id ~= dungeon.id then Panel.HideTip(chip) end
        chip.id = dungeon.id
        chip.label:SetText(dungeon.name)
        Panel.Tooltip(chip, dungeon.name, S.Text("Click to pick or drop this dungeon; none picked searches all."))
    end
    Panel.dungeons = #list
end

-- True while every picked dungeon has its chip.
function Panel.Offers(config)
    local offered = {}
    for i = 1, Panel.dungeons do offered[Panel.chips[i].id] = true end
    for _, id in ipairs((Filters.Groups(config.activities))) do
        if not offered[id] then return false end
    end
    return true
end

-- The dungeon section, captioned while there is a dungeon; returns the y below it.
local function Dungeons(config)
    local count = Panel.dungeons
    local _, picked = Filters.Groups(config.activities)
    Panel.dungeonCaption:SetShown(count > 0)
    for i, chip in ipairs(Panel.chips) do
        chip:SetShown(i <= count)
        if i <= count then
            Place(chip, i, -G.caption)
            chip.selected = picked[chip.id] == true
        end
    end
    return count > 0 and -(G.caption + Grid(count) + G.section) or 0
end

-- The match line, right of the group filter caption: the listings path
-- repaints it alone and the layout never moves for it.
function Panel.Count()
    local match, total = Rows.Count()
    Panel.count:SetShown(match ~= nil)
    if match then Panel.count:SetText(S.Text("%d of %d groups match"):format(match, total)) end
end

-- Lays out the controls and sets their states; Panel.Paint colours them.
-- Returns the height they take (0 when hidden).
function Panel.Draw(config, shown)
    Panel.body:SetShown(shown)
    if not shown then
        Panel.list:Hide()
        return 0
    end
    local y = Dungeons(config)
    Panel.filterCaption:ClearAllPoints()
    Panel.filterCaption:SetPoint("TOPLEFT", 0, y)
    Panel.count:ClearAllPoints()
    Panel.count:SetPoint("TOPRIGHT", 0, y)
    for i, chip in ipairs(Panel.toggles) do
        Place(chip, i, y - G.caption)
        chip.selected = config[chip.key] == true
    end
    y = y - G.caption - Grid(#Panel.toggles) - G.section
    local show = config.hideDeclined == true or Rows.state.now ~= nil or P.GroupFinderStatistics.DeclineTime() ~= nil
    Panel.declined:SetShown(show)
    if show then
        Panel.declined.selected = config.hideDeclined == true
        Place(Panel.declined, 1, y + G.section - G.gap)
        y = y - G.chip - G.gap
    end
    Panel.lower:ClearAllPoints()
    Panel.lower:SetPoint("TOPLEFT", 0, y)
    -- A redraw during a drag would move the thumb back under the cursor.
    if not Panel.slider:IsDraggingThumb() then
        Panel.slider:SetValue(config.minimumRating)
        ScoreLabel(Panel.slider, config.minimumRating)
    end
    for index, row in ipairs(Panel.rows) do row.selected = config.difficulty == index end
    Panel.difficulty.label:SetText(S.Text("Difficulty: %s"):format(S.Text(Rule("difficulty").choices[config.difficulty])))
    Panel.search.label:SetText(S.Text(Filters.Pending(config) and "Search to apply" or "Search"))
    Panel.Count()
    return LOWER - y
end
