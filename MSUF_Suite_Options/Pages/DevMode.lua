local _, P = ...
local Dev, M, Tr = P.Suite.DevMode, P.M, P.Tr
local Animation = P.Suite.DevBarAnimation
local PAGE, TITLE = "suite_devMode", "Dev Mode"
local LOG_SECTION, FORCE_SECTION = PAGE .. "_logging", PAGE .. "_restrictions"
local TAINT = "taintLog"

-- Section controls start below the section title; notes ride on tooltips.
local TOP = -40
local function Note(widget, title, text)
    if widget then M.AddTooltip(widget, Tr(title), Tr(text), { hook = true }) end
end

local function TaintLevel(ctx, body, width, y, current)
    local choices = {
        { value = "0", text = Tr("Off") },
        { value = "1", text = Tr("Basic") },
        { value = "2", text = Tr("Verbose") },
    }
    if current ~= "0" and current ~= "1" and current ~= "2" then
        choices[#choices + 1] = { value = current, text = current }
    end
    local dropdown = M.BindDropdownAt(ctx, body, Tr("Taint logging"), 16, y, choices, width,
        function() return Dev.Read(TAINT) end,
        function(value) Dev.Report(Dev.Set(TAINT, value)) end,
        P.Meta(PAGE, "devMode", TAINT, "ephemeral", LOG_SECTION))
    Note(dropdown, "Taint logging", "Writes Logs/taint.log; reload the UI before reproducing an issue.")
    return y - 62
end

local function BuildLogging(ctx, builder)
    local body = builder:Section(Tr("Taint logging"), 120)
    local width = math.max(208, (P.HM.GetSectionWidth(body) or builder.width or 720) - 64)
    local y = TOP
    local current = Dev.Read(TAINT)
    if current then
        y = TaintLevel(ctx, body, width, y, current)
    else
        local unavailable = P.Text(body, "Taint logging is unavailable on this client.", 16, y, width)
        y = y - 10 - math.ceil(unavailable:GetStringHeight())
    end
    local report = Dev.GetTaintReport()
    if report then
        local button = P.Button(ctx, body, "Taint Report", 16, y, width, report.Show, nil,
            P.Meta(PAGE, "devMode", "taintReport", "ephemeral", LOG_SECTION))
        y = y - button:GetHeight() - 12
    end
    P.FinishBody(builder, body, y)
end

local function RestrictionSwitch(ctx, body, entry, width, y)
    local key = entry.key
    local switch = M.BindSwitchAt(ctx, body, Tr(entry.label), 16, y, width,
        function() return Dev.Read(key) == "1" end,
        function(value) Dev.Report(Dev.Set(key, value and "1" or "0")) end,
        P.Meta(PAGE, "devMode", key, "ephemeral", FORCE_SECTION))
    Note(switch, entry.label, "Simulated combat can close this menu.")
end

local function BuildRestrictions(ctx, builder)
    local body = builder:Section(Tr("Forced addon restrictions"), 120)
    local width = math.max(208, (P.HM.GetSectionWidth(body) or builder.width or 720) - 64)
    local y = TOP
    local supported = false
    for _, entry in ipairs(Dev.restrictions) do
        if Dev.Read(entry.key) then
            supported = true
            RestrictionSwitch(ctx, body, entry, width, y)
            y = y - 36
        end
    end
    if supported then
        local force = P.Button(ctx, body, "Force all addon restrictions", 16, y, width,
            function() Dev.Report(Dev.SetAll(true)) end, nil,
            P.Meta(PAGE, "devMode", "force", "ephemeral", FORCE_SECTION), { wrap = true })
        Note(force, "Force all addon restrictions", "Simulated combat can close this menu.")
        y = y - force:GetHeight() - 12
    end
    local stop = P.Button(ctx, body, "Turn off all diagnostics", 16, y, width,
        function() Dev.Report(Dev.SetAll(false)) end, nil,
        P.Meta(PAGE, "devMode", "stop", "ephemeral", FORCE_SECTION), { wrap = true })
    P.FinishBody(builder, body, y - stop:GetHeight() - 12)
end

local STUTTER_SECTION = PAGE .. "_stutter"

-- One stateless action: it reads the monitor at the click, so a run that
-- ended by itself never leaves a control showing a stale state.
local function ToggleStutter()
    local monitor = Dev.GetStutterMonitor()
    Dev.ToggleStutter(not (monitor and monitor.IsRunning()))
end

-- MSUF 7.0 hosts the monitor; an older host gets a note instead of controls.
local function BuildStutter(ctx, builder)
    local body = builder:Section(Tr("Stutter monitor"), 120)
    local width = math.max(208, (P.HM.GetSectionWidth(body) or builder.width or 720) - 64)
    local y = TOP
    if not Dev.GetStutterMonitor() then
        local note = P.Text(body, "Update MSUF to use the stutter monitor.", 16, y, width)
        P.FinishBody(builder, body, y - 10 - math.ceil(note:GetStringHeight()))
        return
    end
    local toggle = P.Button(ctx, body, "Start or stop stutter monitor", 16, y, width, ToggleStutter, nil,
        P.Meta(PAGE, "devMode", "stutterMonitor", "ephemeral", STUTTER_SECTION))
    Note(toggle, "Start or stop stutter monitor", "Stops after 10 minutes or 25 spikes and uploads nothing.")
    y = y - toggle:GetHeight() - 8
    local report = P.Button(ctx, body, "Stutter Report", 16, y, width, Dev.ShowStutterReport, nil,
        P.Meta(PAGE, "devMode", "stutterReport", "ephemeral", STUTTER_SECTION))
    P.FinishBody(builder, body, y - report:GetHeight() - 12)
end

local barKind, oneAtATime = "all", false
local BAR_SECTION = PAGE .. "_bars"

local function StartBars()
    local ok, reason = Animation.Start(barKind, oneAtATime)
    if reason == "preview" then
        P.Suite.Print(Tr("Close Edit Mode before animating live bars."))
    else
        Dev.Report(ok, reason)
    end
end

local function BuildBarAnimation(ctx, builder)
    local body = builder:Section(Tr("Live bar animation"), 120)
    local width = math.max(208, (P.HM.GetSectionWidth(body) or builder.width or 720) - 64)
    local y = TOP
    local choices = {
        { value = "all", text = Tr("All bars") },
        { value = "health", text = Tr("Health bars") },
        { value = "power", text = Tr("Power Bars") },
        { value = "class", text = Tr("Class resources") },
        { value = "cast", text = Tr("Castbars") },
    }
    if P.Suite.Client.isForever then
        choices[#choices + 1] = { value = "swing", text = Tr("Swing Timers") }
    end
    M.BindDropdownAt(ctx, body, Tr("Bars to animate"), 16, y, choices, width,
        function() return barKind end,
        function(value)
            barKind = value
            if Animation.IsRunning() then StartBars() end
        end,
        P.Meta(PAGE, "devMode", "barKind", "ephemeral", BAR_SECTION))
    y = y - 62
    M.BindSwitchAt(ctx, body, Tr("One bar at a time"), 16, y, width,
        function() return oneAtATime end,
        function(value)
            oneAtATime = value == true
            if Animation.IsRunning() then StartBars() end
        end,
        P.Meta(PAGE, "devMode", "barSequence", "ephemeral", BAR_SECTION))
    y = y - 36
    M.BindSwitchAt(ctx, body, Tr("Animate bar text"), 16, y, width,
        Animation.IsTextEnabled, Animation.SetTextEnabled,
        P.Meta(PAGE, "devMode", "barTextAnimation", "ephemeral", BAR_SECTION))
    y = y - 36
    local animate = M.BindSwitchAt(ctx, body, Tr("Animate live bars"), 16, y, width,
        Animation.IsRunning,
        function(value)
            if value then StartBars() else Animation.Stop() end
        end,
        P.Meta(PAGE, "devMode", "barAnimation", "ephemeral", BAR_SECTION))
    Note(animate, "Animate live bars", "Runs outside combat and stops when combat starts.")
    P.FinishBody(builder, body, y - 36)
end

local function BuildMenuVisibility(ctx, builder)
    local body = builder:Section(Tr("Menu"), 76)
    local width = math.max(208, (P.HM.GetSectionWidth(body) or builder.width or 720) - 64)
    local toggle = M.BindSwitchAt(ctx, body, Tr("Show Dev Mode in menu"), 16, TOP, width,
        Dev.IsShownInMenu,
        function(value) Dev.SetShownInMenu(value) end,
        P.Meta(PAGE, "devMode", "showInMenu", "ephemeral", PAGE .. "_menu"))
    Note(toggle, "Show Dev Mode in menu", "Keeps Dev Mode pinned in the sidebar even while no diagnostic is active.")
    P.FinishBody(builder, body, TOP - 36)
end

local function Build(ctx)
    if ctx.searchRows then return end
    local builder = P.W.PageBuilder(ctx)
    BuildMenuVisibility(ctx, builder)
    BuildLogging(ctx, builder)
    BuildRestrictions(ctx, builder)
    BuildStutter(ctx, builder)
    BuildBarAnimation(ctx, builder)
end

P.RegisterPage({ key = PAGE, label = TITLE, title = TITLE, build = Build, reset = false,
    icon = { 4, 2 }, nav = "general", navOrder = 4,
    aliases = { "dev mode", "developer mode", "taint", "taintlog", "secret values", "entwicklermodus" } })
