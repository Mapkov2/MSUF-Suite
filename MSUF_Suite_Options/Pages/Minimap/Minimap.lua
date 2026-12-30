local _, P = ...
local Suite, S, Tr = P.Suite, P.S, P.Tr
local PAGE, ID = "suite_minimap", "minimap"
-- The Minimap page (Suite pattern v2): Parts | Preview | Inspector on the
-- shared editor shell (Menu/EditorShell.lua). The registry
-- (MinimapRegistry.lua) puts every setting in one part and group; the
-- adapter (MinimapAdapter.lua) answers the shell; the preview
-- (MinimapPreview.lua) is the preview column. This file keeps the gates and
-- the page build.
local WEATHER, SHAPE, TOOLTIP = Suite.MinimapWeatherDisplay, Suite.MinimapShape, Suite.MinimapInfoTooltip

local ELEMENTS = { showTracking = "Tracking", showCalendar = "Calendar", showMail = "Mail", showCrafting = "Crafting",
    showExternalEvent = "ExternalEvent",
    showDifficulty = "Difficulty", showLanding = "Landing", landingIcon = "Landing", showCompartment = "Compartment" }
local WEATHER_TEXT_CONTROLS = { Font = true, Size = true, Outline = true, Rendering = true,
    Shadow = true, ShadowOpacity = true, ShadowDistance = true, Color = true, ClassColor = true, Width = true }
-- Texts that take their color from a state show their own color only without it.
local STATE_COLORS = { infoFPSColor = "infoStatusColors", infoLatencyColor = "infoStatusColors",
    infoDurabilityColor = "infoDurabilityStatusColors", infoLocationColor = "infoLocationZoneColor" }
-- Client capabilities come from the runtime once it is loaded; before that
-- every control stays editable and the runtime ignores what it cannot do.
P.Gates[ID] = function(rule, key)
    if key == "meterWindow" or key == "meterSide" or key == "meterGap" then
        local meter = S.Config("damageMeter")
        local selected = P.Get(ID, "meterWindow")
        if not meter or not meter.enabled or not S.states.damageMeter.active then
            if key == "meterWindow" and selected > 1 then return true end -- allow switching off
            if meter and meter.enabled then return false, Suite.StatusText(S.Status("damageMeter"), Tr) end
            return false, Tr("Turn on \"%s\" to change this."):format(Tr("Damage Meter"))
        end
        if key ~= "meterWindow" and selected > meter.windowCount + 1 then
            return false, Tr("Choose %s for \"%s\"."):format(Tr("Window %d"):format(1), Tr("Damage meter")), "meterWindow", "choice"
        end
    end
    if key == "infoWeatherIconStyle" or key == "infoWeatherIconSize" then
        if P.Get(ID, "infoWeatherDisplay") == WEATHER.TEXT then
            return false, Tr("Choose %s for \"%s\"."):format(
                Tr("Icon only") .. " / " .. Tr("Icon and text"), Tr("Weather display")), "infoWeatherDisplay", "choice"
        end
        return true
    end
    if WEATHER_TEXT_CONTROLS[key:match("^infoWeather(.+)$")] and P.Get(ID, "infoWeatherDisplay") == WEATHER.ICON then
        return false, Tr("Choose %s for \"%s\"."):format(
            Tr("Text only") .. " / " .. Tr("Icon and text"), Tr("Weather display")), "infoWeatherDisplay", "choice"
    end
    local state = STATE_COLORS[key]
    if state and P.Get(ID, state) then
        return false, Tr("Turn off \"%s\" to change this."):format(Tr(P.catalog[ID].rules[state].label)), state, true
    end
    if rule.section == "specialization" and not Suite.CanShowMinimapSpecialization() then return false end
    local prefix = key:match("^(info%a+)Shadow")
    if prefix then
        prefix = prefix:gsub("Shadow.*$", "")
        if P.Get(ID, prefix .. "Rendering") == Suite.FontRendering.SLUG then
            return false, Tr("Choose %s for \"%s\"."):format(
                Tr("Smooth") .. " / " .. Tr("Sharp / pixel"), Tr("Font rendering")), prefix .. "Rendering", "choice"
        end
        if key ~= prefix .. "Shadow" and not P.Get(ID, prefix .. "Shadow") then
            return false, Tr("Turn on \"%s\" to change this."):format(Tr("Text shadow")), prefix .. "Shadow", false
        end
    end
    if rule.key == "shape" and S.CanShapeMinimap and not S.CanShapeMinimap() then return false end
    if (key == "queueStatusEnabled" or key == "queueStatusSize") and P.Get(ID, "queueStatusHidden") then
        return false, Tr("Turn off \"%s\" to change this."):format(Tr("Hide queue status eye")),
            "queueStatusHidden", true
    end
    if rule.key == "hoverHeight" and P.Get(ID, "shape") == SHAPE.CIRCLE then
        return false, Tr("Choose %s for \"%s\"."):format(
            Tr("Square") .. " / " .. Tr("Wide rectangle (3:2)"), Tr("Map shape")), "shape", "choice"
    end
    if rule.infoField and S.CanShowMinimapInfo and not P.Get(ID, key) and not S.CanShowMinimapInfo(rule.infoField) then
        return false
    end
    local element = ELEMENTS[rule.key]
    -- Retail creates the expansion button lazily; its setting must be editable
    -- before the Blizzard_ExpansionLandingPage addon has loaded.
    if element == "Landing" and not Suite.Client.isForever then return true end
    if element and S.MinimapElementAvailable and not S.MinimapElementAvailable(element) then return false end
    return true
end

-- Lockout and Great Vault tooltips depend on client APIs.
local function TooltipChoice(index)
    if index ~= TOOLTIP.LOCKOUTS and index ~= TOOLTIP.VAULT then return true end
    return not S.CanShowMinimapTooltip or S.CanShowMinimapTooltip(index) and true or false
end
-- Keep the saved slot numbers stable. Resolve names when the menu opens,
-- including after a profile change or a change to the number of windows.
local function MeterWindowChoice(value)
    if value == 1 then return true end
    local slot = value - 1
    local config = S.Config("damageMeter")
    if not config or not config.enabled or not S.states.damageMeter.active or slot < 1 or slot > config.windowCount then return false end
    local kind = Suite.DamageMeterTypeLabels[config["w" .. slot .. "Type"]]
    return true, kind and (Tr("Window %d"):format(slot) .. " · " .. Tr(kind))
end
P.ChoiceGates[ID] = { infoClockTooltip = TooltipChoice, infoFPSTooltip = TooltipChoice, infoLatencyTooltip = TooltipChoice,
    meterWindow = MeterWindowChoice }

------------------------------------------------------------------ page
-- Compass and arrows already opens navigation settings.
-- ui: the built page (nil while only the row's width is asked); the module switch stands on the Looks tab.
local function TopSpec(ui)
    local section = PAGE .. "_minimap_shown"
    return { page = PAGE, module = ID, flow = true,
        switch = { page = PAGE, shown = ui and function() return P.MinimapLooks.Tab(ui) == "looks" end,
            meta = P.Meta(PAGE, ID, "enabled", "setting", section) },
        buttons = {
        { id = "resetMap", label = "Reset Minimap", role = "destructive", click = function()
            if P.Combat() then return end
            P.Confirm("minimap-reset", Tr("Reset the minimap settings to their defaults?"), function()
                local keys = { "drawerKeep", "drawerHide" } -- The picker edits these hidden text fields.
                for key, rule in pairs(P.catalog[ID].rules) do
                    if key ~= "enabled" and not rule.hidden then keys[#keys + 1] = key end
                end
                P.ResetRules(ID, nil, nil, keys)
            end, Tr("Reset"))
        end, meta = P.Meta(PAGE, ID, "resetMap", "action", section) },
        { id = "reload", label = "Reload UI", click = function() ReloadUI() end,
          shown = function() return P.ReloadRequired(ID) end,
          meta = P.Meta(PAGE, ID, "reload", "action", section) },
    } }
end

-- The tabs Looks | Minimap | Compass and arrows (MinimapLooks.lua) sit at the head's left edge.
local function Build(ctx)
    P.EditorShell.Attach(ctx, { module = ID, title = "Minimap", height = 640,
        actions = function(head, shell)
            P.MinimapLooks.Tabs(ctx, head, shell)
            P.EditorTopBar.Actions(ctx, head, shell, TopSpec(shell))
        end,
        room = function(width) return P.EditorTopBar.Room(width, TopSpec()) end,
        initialLayout = P.MinimapLooks.Attach,
        preview = function(shell, parent) return P.BuildMinimapPreview(ctx, parent, shell) end })
    P.MergedRows.Watch(ctx, ID)
end

P.RegisterPage({ key = PAGE, label = "Minimap", title = "Minimap", build = Build, icon = { 2, 0 },
    nav = "interface", navOrder = 2,
    aliases = { "minimap", "map" } })
