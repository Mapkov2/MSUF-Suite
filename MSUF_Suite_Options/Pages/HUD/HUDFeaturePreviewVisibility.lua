local _, P = ...
-- The four HUD displays in representative game situations. Just as the live visibility
-- hub does, a hover restores supported scopes without ever altering their profile setting.
local F, Tr = P.HUDFeaturePreview, P.Tr
local Scene = { global = "dimming", initial = "world", samples = {
    { id = "world", label = "Open world" }, { id = "target", label = "With a target" },
    { id = "combat", label = "In combat" }, { id = "instance", label = "In an instance" }, { id = "taxi", label = "On a flight path" },
} }
F.scenes.hudVisibility = Scene
local ROWS = {
    { key = "includeActionBars", flag = "actionBars", label = "Action bars", icons = {
        "Ability_Warrior_Charge", "Ability_MeleeDamage", "Ability_Warrior_ShieldWall", "Ability_Warrior_BattleShout" } },
    { key = "includeCooldownManager", flag = "cooldownManager", label = "Cooldown Manager", icons = {
        "Spell_Nature_Lightning", "Spell_Frost_Frostbolt02", "Spell_Fire_FlameBolt" } },
    { key = "includeDataTexts", flag = "dataTexts", label = "Data bars", text = true },
    { key = "includeProcAlerts", flag = "procAlerts", label = "Proc alerts", icons = { "Spell_Holy_InnerFire" } },
}

function Scene.build(ui)
    ui.hudScopes = {}
    for i, item in ipairs(ROWS) do
        local row = CreateFrame("Frame", nil, ui.stage)
        row:SetPoint("TOP", ui.stage, "TOP", 0, -20 - (i - 1) * 63)
        row:SetSize(190, 53)
        local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        title:SetPoint("TOPLEFT")
        title:SetText(Tr(item.label))
        local surface = CreateFrame("Frame", nil, row)
        surface:SetPoint("BOTTOMLEFT")
        surface:SetPoint("BOTTOMRIGHT")
        surface:SetHeight(31)
        local back = surface:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(.10, .14, .18, .95)
        for n, icon in ipairs(item.icons or {}) do
            local region = surface:CreateTexture(nil, "ARTWORK")
            region:SetPoint("LEFT", 5 + (n - 1) * 30, 0)
            region:SetSize(25, 25)
            region:SetTexture("Interface\\Icons\\" .. icon)
            region:SetTexCoord(.07, .93, .07, .93)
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
    if not config.enabled or config.worldOnly and scene == "instance" then return false end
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

function Scene.paint(ui, config)
    local dim = Dim(config, ui.sample) and config.opacity < 100
    if dim ~= ui.hudDim or ui.dimDelay ~= config.delay then
        if ui.dimTimer then ui.dimTimer:Cancel() ui.dimTimer = nil end
        ui.dimDelay, ui.hudDim = config.delay, dim
        ui.dimReady = dim and config.delay == 0
        if dim and config.delay > 0 then
            ui.dimTimer = P.MenuTimer.NewTimer(config.delay, function()
                ui.dimTimer, ui.dimReady = nil, true
                ui:Paint()
            end)
        end
    end
    for _, view in ipairs(ui.hudScopes) do
        view.row:SetWidth(math.max(32, math.min(190, ui.width - 18)))
        local support = view.item.flag ~= "procAlerts"
        local hover = support and config.hover and ui.hovered == view.item.key
        view.surface:SetAlpha(ui.dimReady and config[view.item.flag] and not hover and config.opacity / 100 or 1)
    end
end
