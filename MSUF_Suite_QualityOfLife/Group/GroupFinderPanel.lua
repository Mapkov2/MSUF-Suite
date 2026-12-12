local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Filters, Rows = P.GroupFinderFilters, P.GroupFinderResultRows
-- The filter controls of the group finder panel. A change is stored at once,
-- in the profile and in Blizzard's saved filter. Server-side filters wait for
-- a search (Search shows that); client-side rules repaint the listings.
local Panel = { chips = {}, toggles = {}, buttons = {}, dungeons = 0 }
P.GroupFinderPanel = Panel
-- LOWER: the score to match-count block, its count row always reserved.
local ID, PITCH, LOWER = "groupFinderTools", 22, 106
Panel.KEYS = { "activities", "difficulty", "minimumRating", "needsRole", "hasTank", "hasHealer", "battleRes", "bloodlust",
    "needsMyClass" }
local TOGGLES = {
    { key = "hasTank", title = "Has tank", tip = "Searches only for groups that already have a tank." },
    { key = "hasHealer", title = "Has healer", tip = "Searches only for groups that already have a healer." },
    { key = "needsRole", title = "Room for me",
        tip = "Dims groups with no free seat for your roles or party; with one role ticked, the search skips them." },
    { key = "battleRes", title = "Battle res", tip = "Dims groups without a battle res unless your party already brings one." },
    { key = "bloodlust", title = "Bloodlust", tip = "Dims groups without Bloodlust unless your party already brings it." },
    { key = "needsMyClass", title = "No other %s", tip = "Searches only for groups without another player of your class." },
}

local function Config() return S.instances[ID].config end
local function Rule(key) return S.catalog[ID].rules[key] end

function Panel.Text(parent, size)
    local text = S.CreateFontString(parent, nil, "OVERLAY")
    S.SetFont(text, nil, size, "")
    text:SetJustifyH("LEFT")
    return text
end

local function Tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tipTitle, 1, 1, 1)
    GameTooltip:AddLine(self.tip, 1, .82, 0, true)
    GameTooltip:Show()
end
local function HideTip() GameTooltip:Hide() end
local function Tooltip(widget, title, tip)
    widget.tipTitle, widget.tip = title, tip
    widget:SetScript("OnEnter", Tip)
    widget:SetScript("OnLeave", HideTip)
end

function Panel.Button(parent, title, width, action)
    local button = S.CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(S.Text(title))
    button:SetScript("OnClick", action)
    Panel.buttons[#Panel.buttons + 1] = button
    return button
end

local function Commit(key, value)
    if S.Set(ID, key, value) then Filters.Apply() end
end

local function Chip(parent, onClick)
    local chip = S.CreateFrame("Button", nil, parent)
    chip:SetSize(116, 20)
    chip.fill = S.CreateTexture(chip, nil, "BACKGROUND")
    chip.fill:SetAllPoints(chip)
    chip.label = Panel.Text(chip, 11)
    chip.label:SetPoint("LEFT", 6, 0)
    chip.label:SetPoint("RIGHT", -6, 0)
    chip.label:SetWordWrap(false)
    chip:SetScript("OnClick", onClick)
    return chip
end

local function PaintChip(chip, on, style)
    S.QoLColor(chip.fill, on and style.accent or style.border, on and .9 or .35)
    chip.label:SetTextColor(S.RGB(on and style.background or style.text))
end

local function PickDungeon(chip) Commit("activities", Filters.Toggle(Config().activities, chip.id)) end
local function Flip(chip) Commit(chip.key, not Config()[chip.key]) end

local function ScoreLabel(_, value)
    Panel.score:SetText(S.Text("Minimum leader score: %s"):format(value > 0 and math.floor(value) or S.Text("Off")))
end

local function CommitScore(bar)
    local step = Rule("minimumRating").step
    local value = math.floor(bar:GetValue() / step + .5) * step
    if value ~= Config().minimumRating then Commit("minimumRating", value) end
end

local function MyScore()
    local score, rule = C_ChallengeMode.GetOverallDungeonScore(), Rule("minimumRating")
    if not S.Finite(score) then return end
    Commit("minimumRating", math.min(math.max(math.floor(score / rule.step) * rule.step, rule.min), rule.max))
end

local function DifficultyMenu(button)
    local choices = Rule("difficulty").choices
    S.ContextMenu(button, function(_, root)
        for index, label in ipairs(choices) do
            root:CreateRadio(S.Text(label), function() return Config().difficulty == index end,
                function() Commit("difficulty", index) end)
        end
    end)
end

local function Reset()
    local rules, values = S.catalog[ID].rules, {}
    for _, key in ipairs(Panel.KEYS) do values[key] = rules[key].default end
    if S.ResetKeys(ID, values) then Filters.Apply() end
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
    bar:SetPoint("TOPLEFT", 8, -18)
    bar:SetPoint("TOPRIGHT", -8, -18)
    bar:SetHeight(14)
    bar:SetMinMaxValues(rule.min, rule.max)
    bar:SetValueStep(rule.step)
    bar:SetObeyStepOnDrag(true)
    bar:EnableMouse(true)
    bar.track = S.CreateTexture(bar, nil, "BACKGROUND")
    bar.track:SetPoint("LEFT")
    bar.track:SetPoint("RIGHT")
    bar.track:SetHeight(4)
    bar.thumb = S.CreateTexture(bar, nil, "OVERLAY")
    bar.thumb:SetSize(8, 14)
    bar:SetThumbTexture(bar.thumb)
    bar:SetScript("OnValueChanged", ScoreLabel)
    bar:SetScript("OnMouseUp", CommitScore)
    Tooltip(bar, S.Text("Minimum leader score"), S.Text("Searches only for groups whose leader has at least this Mythic+ score."))
    return bar
end

-- Score, difficulty, Search, Reset filters and the match count: one block
-- that moves down with the dungeon rows.
local function Lower(body)
    local lower = S.CreateFrame("Frame", nil, body)
    lower:SetSize(252, LOWER)
    Panel.score = Panel.Text(lower, 11)
    Panel.score:SetPoint("TOPLEFT", 8, -2)
    local mine = Panel.Button(lower, "My score", 80, MyScore)
    mine:SetPoint("TOPRIGHT", -8, 2)
    Tooltip(mine, S.Text("My score"), S.Text("Sets the minimum to your own Mythic+ score."))
    Panel.slider = Slider(lower)
    Panel.difficulty = Panel.Button(lower, "Difficulty", 236, DifficultyMenu)
    Panel.difficulty:SetPoint("TOPLEFT", 8, -38)
    local search = S.CreateFrame("Button", nil, lower, "UIPanelButtonTemplate, InsecureActionButtonTemplate")
    search:SetSize(116, 22)
    search:SetPoint("TOPLEFT", 8, -64)
    search:RegisterForClicks("LeftButtonUp")
    search:SetAttribute("useOnKeyDown", false)
    search:SetScript("PreClick", PreClick)
    Tooltip(search, S.Text("Search"), S.Text("Searches with these filters."))
    Panel.buttons[#Panel.buttons + 1], Panel.search = search, search
    Panel.pending = S.CreateTexture(lower, nil, "OVERLAY")
    Panel.pending:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -1)
    Panel.pending:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -1)
    Panel.pending:SetHeight(2)
    local reset = Panel.Button(lower, "Reset filters", 116, Reset)
    reset:SetPoint("TOPLEFT", 128, -64)
    Tooltip(reset, S.Text("Reset filters"), S.Text("Clears every filter on this panel; the statistics stay."))
    Panel.count = Panel.Text(lower, 11)
    Panel.count:SetPoint("TOPLEFT", 8, -92)
    Panel.lower = lower
end

function Panel.Build(frame)
    local body = S.CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 0, -32)
    body:SetSize(252, 1)
    Panel.body = body
    local class = S.PublicText((UnitClass("player")))
    for i, spec in ipairs(TOGGLES) do
        local chip = Chip(body, Flip)
        chip.key = spec.key
        local title = spec.key ~= "needsMyClass" and S.Text(spec.title)
            or class and S.Text(spec.title):format(class) or S.Text("No other player of my class")
        chip.label:SetText(title)
        Tooltip(chip, title, S.Text(spec.tip))
        Panel.toggles[i] = chip
    end
    Lower(body)
end

local function Place(widget, index, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", (index - 1) % 2 * 120 + 8, y - math.floor((index - 1) / 2) * PITCH)
end

-- Blizzard's season dungeon list, read once per search panel show: a chip
-- gets its dungeon, name and tooltip here, not on each draw.
function Panel.LoadDungeons()
    local list, chips = Filters.Dungeons(), Panel.chips
    for i, dungeon in ipairs(list) do
        local chip = chips[i] or Chip(Panel.body, PickDungeon)
        chips[i] = chip
        chip.id = dungeon.id
        chip.label:SetText(dungeon.name)
        Tooltip(chip, dungeon.name, S.Text("Click to pick or drop this dungeon; none picked searches all."))
    end
    Panel.dungeons = #list
end

-- The dungeon buttons, two per row; returns the y below them.
local function Dungeons(config, style)
    local count = Panel.dungeons
    local _, picked = Filters.Groups(config.activities)
    for i, chip in ipairs(Panel.chips) do
        chip:SetShown(i <= count)
        if i <= count then
            Place(chip, i, 0)
            PaintChip(chip, picked[chip.id], style)
        end
    end
    return -math.ceil(count / 2) * PITCH - (count > 0 and 6 or 0)
end

-- The match line, on its own reserved row: the listings path repaints it alone.
function Panel.Count()
    local match, total = Rows.Count()
    Panel.count:SetShown(match ~= nil)
    if match then Panel.count:SetText(S.Text("%d of %d groups match"):format(match, total)) end
end

-- Lays out and paints the controls; returns the height they take (0 when hidden).
function Panel.Draw(config, shown)
    Panel.body:SetShown(shown)
    if not shown then return 0 end
    local style = S.QoLStyle(config)
    local y = Dungeons(config, style)
    for i, chip in ipairs(Panel.toggles) do
        Place(chip, i, y)
        PaintChip(chip, config[chip.key] == true, style)
    end
    y = y - math.ceil(#Panel.toggles / 2) * PITCH - 6
    Panel.lower:ClearAllPoints()
    Panel.lower:SetPoint("TOPLEFT", 0, y)
    S.QoLColor(Panel.slider.track, style.border, .8)
    S.QoLColor(Panel.slider.thumb, style.accent, 1)
    -- A redraw during a drag would move the thumb back under the cursor.
    if not Panel.slider:IsDraggingThumb() then
        Panel.slider:SetValue(config.minimumRating)
        ScoreLabel(Panel.slider, config.minimumRating)
    end
    Panel.difficulty:SetText(S.Text("Difficulty: %s"):format(S.Text(Rule("difficulty").choices[config.difficulty])))
    local pending = Filters.Pending(config)
    Panel.search:SetText(S.Text(pending and "Search to apply" or "Search"))
    Panel.pending:SetShown(pending)
    S.QoLColor(Panel.pending, style.accent, 1)
    Panel.Count()
    return LOWER - y
end

function Panel.Style(skin)
    for _, button in ipairs(Panel.buttons) do skin:SkinButton(button) end
end
