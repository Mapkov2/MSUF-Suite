local _, P = ...
-- The planner's navigation and page content are separate. Turning off a reminder
-- stops its automatic prompt, while the corresponding planner page remains available.
local F, Tr = P.HUDFeaturePreview, P.Tr
local Scene = { global = "planner", initial = "board",
    samples = { { id = "board", label = "Adventure planner" }, { id = "event", label = "Ready check and instance reminders" } } }
F.scenes.planningTools = Scene
local TABS = {
    { key = "weekly", label = "Weekly overview", flag = "weekly" },
    { key = "preparation", label = "Preparation", flag = "preparation" },
    { key = "raidArchive", label = "Raid archive", flag = "raidHistory" },
    { key = "loadouts", label = "Instance loadouts", flag = "loadouts", retail = true },
    { key = "notes", label = "Instance notes and checklists", flag = "entryNotes" },
}
local function Label(frame, text, template)
    local label = frame:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    label:SetText(Tr(text))
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end
local function Tile(parent, text)
    local frame = CreateFrame("Frame", nil, parent)
    frame.fill = frame:CreateTexture(nil, "BACKGROUND")
    frame.fill:SetAllPoints()
    frame.text = Label(frame, text)
    frame.text:SetPoint("LEFT", 8, 0)
    frame.text:SetPoint("RIGHT", -5, 0)
    return frame
end

function Scene.build(ui)
    local board = CreateFrame("Frame", nil, ui.stage)
    board:SetPoint("TOPLEFT", 8, -24)
    board:SetPoint("BOTTOMRIGHT", -8, 24)
    ui.board, ui.plannerTabs, ui.pageKey = board, {}, "weekly"
    local title = Label(board, "Adventure planner", "GameFontNormal")
    title:SetPoint("TOPLEFT", 4, -4)
    ui:Target("planner", title, 13)
    for _, spec in ipairs(TABS) do
        if not spec.retail or not P.Suite.Client.isForever then
            local tile = Tile(board, spec.label)
            ui.plannerTabs[#ui.plannerTabs + 1] = { spec = spec, tile = tile }
            ui:Target(spec.key, tile, 14)
        end
    end
    ui.page = CreateFrame("Frame", nil, board)
    ui.heading = Label(ui.page, "", "GameFontNormal")
    ui.heading:SetPoint("TOPLEFT", 8, -6)
    ui.heading:SetPoint("TOPRIGHT", -4, -6)
    ui.heading:SetWordWrap(true)
    ui.content = Label(ui.page, "")
    ui.content:SetPoint("TOPLEFT", ui.heading, "BOTTOMLEFT", 0, -13)
    ui.content:SetPoint("RIGHT", ui.page, "RIGHT", -4, 0)
    ui.content:SetJustifyV("TOP")
    ui.content:SetWordWrap(true)
end

function Scene.select(ui, key)
    for _, tab in ipairs(ui.plannerTabs) do
        if tab.spec.key == key then ui.pageKey = key return end
    end
end

local function SavedRows(plan, key)
    if not (plan and plan.Active() and not P.Combat()) then return end
    if key == "weekly" then return plan.Weekly.Rows(false) end
    if key == "notes" then return plan.Notes.Rows(false) end
    if key == "raidArchive" then return plan.History.Attempts("", false) end
    if key == "loadouts" then return plan.Loadouts.Rows() end
    if key == "preparation" then return P.S.PlanningReadiness() end
end

local EXAMPLES = {
    weekly = { "Visited characters", "Active instance lockouts" },
    preparation = { "Durability", "Current loadout", "Gear details" },
    raidArchive = { "Saved raid attempts" },
    loadouts = { "Talents", "Equipment", "Loot specialization" },
    notes = { "Personal instance notes", "[ ] Repair equipment" },
}
local PROMPTS = { preparation = "Personal preparation check", loadouts = "Instance loadouts", notes = "Personal instance notes" }
local function Content(ui, config, spec)
    if ui.sample == "event" then
        local prompt = PROMPTS[spec.key]
        return prompt and config.enabled and config[spec.flag] and Tr(prompt) or ""
    end
    if spec.key == "raidArchive" and not config.raidHistory then return "" end
    local plan = P.S.PlanningTools
    local rows = SavedRows(plan, spec.key)
    local lines = {}
    if rows then
        if #rows == 0 then return Tr("Select an entry to see its details.") end
        for index = 1, math.min(4, #rows) do
            local row = rows[index]
            lines[#lines + 1] = row.label or row.name or ""
        end
    else
        for _, name in ipairs(EXAMPLES[spec.key]) do lines[#lines + 1] = Tr(name) end
    end
    return table.concat(lines, "\n\n")
end

function Scene.paint(ui, config)
    local narrow = ui.width < 330
    local rail = narrow and math.floor((ui.width - 30) / 2) or math.min(170, math.floor(ui.width * .42))
    local top = -34
    for i, tab in ipairs(ui.plannerTabs) do
        local selected = tab.spec.key == ui.pageKey
        local col, row = narrow and (i - 1) % 2 or 0, narrow and math.floor((i - 1) / 2) or i - 1
        tab.tile:ClearAllPoints()
        tab.tile:SetPoint("TOPLEFT", ui.board, "TOPLEFT", col * (rail + 4), top - row * 30)
        tab.tile:SetSize(rail, 27)
        tab.tile.fill:SetColorTexture(.14, .26, .36, selected and .95 or .25)
        if selected then
            P.SetTranslatedText(ui.heading, Tr(tab.spec.label))
            ui.content:SetText(Content(ui, config, tab.spec))
        end
    end
    ui.page:ClearAllPoints()
    local y = narrow and top - math.ceil(#ui.plannerTabs / 2) * 30 - 8 or top
    ui.page:SetPoint("TOPLEFT", ui.board, "TOPLEFT", narrow and 0 or rail + 8, y)
    ui.page:SetPoint("BOTTOMRIGHT", ui.board, "BOTTOMRIGHT")
end
