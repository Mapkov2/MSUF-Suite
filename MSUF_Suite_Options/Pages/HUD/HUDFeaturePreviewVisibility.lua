local _, P = ...
-- The HUD displays in representative game situations. Just as the live visibility
-- hub does, a hover restores supported scopes without ever altering their profile setting.
local F, Tr = P.HUDFeaturePreview, P.Tr
local Scene = { global = "dimming", initial = "world", samples = {
    { id = "world", label = "Open world" }, { id = "target", label = "With a target" },
    { id = "mounted", label = "Mounted" }, { id = "raid", label = "In a raid" },
    { id = "combat", label = "In combat" }, { id = "instance", label = "In an instance" }, { id = "taxi", label = "On a flight path" },
} }
F.scenes.hudVisibility = Scene
local ROWS = {
    { key = "includeActionBars", flag = "actionBars", label = "Action Bars", icons = {
        "Ability_Warrior_Charge", "Ability_MeleeDamage", "Ability_Warrior_ShieldWall", "Ability_Warrior_BattleShout" } },
    { key = "includeCooldownManager", flag = "cooldownManager", label = "Cooldown Manager", icons = {
        "Spell_Nature_Lightning", "Spell_Frost_Frostbolt02", "Spell_Fire_FlameBolt" } },
    { key = "includeDamageMeter", flag = "damageMeter", label = "Damage meters", meter = true },
    { key = "includeDataTexts", flag = "dataTexts", label = "Data Bars", text = true },
    { key = "includeProcAlerts", flag = "procAlerts", label = "Proc alerts", icons = { "Spell_Holy_InnerFire" } },
}

local function BuildSamples(ui)
    local bar = CreateFrame("Frame", nil, ui.stage)
    bar:SetPoint("TOP", 0, -4)
    bar:SetSize(190, 18)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.38, .12, .09)
    local light = bar:CreateTexture(nil, "ARTWORK")
    light:SetPoint("LEFT", 10, 0)
    light:SetSize(24, 18)
    light:SetColorTexture(1, .84, .55, .8)
    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER")
    ui.hudTravel, ui.hudLight, ui.hudLabel = bar, light, label
    ui:Target("travel", bar)

    local alerts = CreateFrame("Frame", nil, ui.stage)
    alerts:SetSize(114, 32)
    ui.hudAlerts, ui.hudMarks, ui.hudIcons = alerts, {}, {}
    for i, id in ipairs({ 136183, 136118, 136182 }) do
        local icon = alerts:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(id)
        icon:SetTexCoord(.07, .93, .07, .93)
        icon:SetPoint("CENTER", (i - 2) * 31, 0)
        icon:SetSize(26, 26)
        ui.hudIcons[i] = icon
    end
    for i, side in ipairs({ -1, 1 }) do
        local mark = alerts:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("CENTER", side * 54, 0)
        mark:SetSize(3, 30)
        mark:SetColorTexture(1, .18, .12)
        ui.hudMarks[i] = mark
    end
    ui:Target("alerts", alerts)
end

function Scene.build(ui)
    BuildSamples(ui)
    ui.hudScopes = {}
    for i, item in ipairs(ROWS) do
        local row = CreateFrame("Frame", nil, ui.stage)
        row:SetPoint("TOP", ui.stage, "TOP", 0, -26 - (i - 1) * 42)
        row:SetSize(190, 40)
        local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        title:SetPoint("TOPLEFT")
        title:SetText(Tr(item.label))
        local surface = CreateFrame("Frame", nil, row)
        surface:SetPoint("BOTTOMLEFT")
        surface:SetPoint("BOTTOMRIGHT")
        surface:SetHeight(26)
        local back = surface:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(.10, .14, .18, .95)
        for n, icon in ipairs(item.icons or {}) do
            local region = surface:CreateTexture(nil, "ARTWORK")
            region:SetPoint("LEFT", 5 + (n - 1) * 30, 0)
            region:SetSize(22, 22)
            region:SetTexture("Interface\\Icons\\" .. icon)
            region:SetTexCoord(.07, .93, .07, .93)
        end
        if item.meter then
            for n = 1, 2 do
                local bar = surface:CreateTexture(nil, "ARTWORK")
                bar:SetPoint("TOPLEFT", 5, 7 - n * 11)
                bar:SetSize(n == 1 and 126 or 86, 9)
                bar:SetColorTexture(n == 1 and .85 or .45, .71, n == 1 and .42 or .65, .97)
            end
        end
        if item.text then
            local text = surface:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            text:SetPoint("LEFT", 8, 0)
            text:SetFormattedText("%d %s    %d %s", 60, Tr("FPS"), 32, Tr("ms"))
        end
        ui.hudScopes[i] = { item = item, row = row, surface = surface }
        ui:Target(item.key, row)
    end
end

local function Dim(config, scene)
    if not config.enabled or config.worldOnly and (scene == "instance" or scene == "raid") then return false end
    if config.dimMounted and scene == "mounted" then return true end
    if config.onTaxi and scene == "taxi" then return true end
    if config.mode == 1 then return scene ~= "target" end
    if config.mode == 2 then return scene ~= "combat" end
    return config.mode == 3 and scene ~= "combat" and scene ~= "target"
end

function Scene.hide(ui)
    if ui.dimTimer then ui.dimTimer:Cancel() ui.dimTimer = nil end
    ui.hudDim = nil
    ui.hovered = nil
end

function Scene.hover(ui, key, enter)
    ui.hovered = enter and key or nil
    ui:Paint()
end

local function Samples(ui, c)
    local motion = ui.dimReady and c.idleMotion or 100
    ui.hudTravel:SetWidth(math.max(32, math.min(190, ui.width - 18)))
    ui.hudLight:SetAlpha(motion / 100)
    ui.hudLabel:SetFormattedText("%s  %d%%", Tr("Animation"), motion)
    local size = ui.sample == "raid" and c.compactRaid and math.min(c.alertSize, 20) or c.alertSize
    local alerts = ui.hudAlerts
    alerts:SetScale(math.min(size / 26, 1.6))
    alerts:ClearAllPoints()
    alerts:SetPoint("CENTER", ui.stage, "BOTTOM", 0, 29 / alerts:GetScale())
    for _, mark in ipairs(ui.hudMarks) do mark:SetShown(c.healthAlert) end
    for _, icon in ipairs(ui.hudIcons) do icon:SetShown(c.priorityDebuffs) end
    alerts:SetShown(c.enabled and (c.healthAlert or c.priorityDebuffs))
    ui:Target("alerts", alerts)
end

function Scene.paint(ui, config)
    local mounted = config.dimMounted and ui.sample == "mounted"
    local opacity = mounted and config.mountedOpacity or config.opacity
    local delay = mounted and 0 or config.delay
    local dim = Dim(config, ui.sample) and (opacity < 100 or config.idleMotion < 100)
    if dim ~= ui.hudDim or ui.dimDelay ~= delay then
        if ui.dimTimer then ui.dimTimer:Cancel() ui.dimTimer = nil end
        ui.dimDelay, ui.hudDim = delay, dim
        ui.dimReady = dim and delay == 0
        if dim and delay > 0 then
            ui.dimTimer = P.MenuTimer.NewTimer(delay, function()
                ui.dimTimer, ui.dimReady = nil, true
                ui:Paint()
            end)
        end
    end
    Samples(ui, config)
    for _, view in ipairs(ui.hudScopes) do
        view.row:SetWidth(math.max(32, math.min(190, ui.width - 18)))
        local support = view.item.flag ~= "procAlerts"
        local hover = support and config.hover and ui.hovered == view.item.key
        view.surface:SetAlpha(ui.dimReady and config[view.item.flag] and not hover and opacity / 100 or 1)
    end
end
