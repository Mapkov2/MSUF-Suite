-- Integration of the real meter renderer, Suite controls and host page lifecycle.
-- Geometry is a deterministic client stand-in; this does not prove native pixels.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or root .. "/../MidnightSimpleUnitFrames-7.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { open = false, locale = "deDE", clientScriptBindings = true })
local env, M, world = mw.env, mw.M, mw.world
if not env.GameTooltip.IsOwned then
    function env.GameTooltip:SetOwner(owner) self.owner = owner end
    function env.GameTooltip:IsOwned(owner) return self.owner == owner end
end
assert(not M.frame, "fixture warmed the host before its first open")
-- The shared widgets expose only their local shown flag by default.
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
world.widgets.Methods.SetResizeBounds = function() end
local create = env.CreateFrame
env.CreateFrame = function(...)
    local frame = create(...)
    MenuWorld.FireVisibilityScripts(frame)
    return frame
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = name ~= "EllesmereUIDamageMeters"
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end,
    LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
-- Public samples need native string sinks, not the generic API sentinel tables.
-- Label the chosen precision in both supported formatter interfaces.
local function SampleValue(value, points)
    for _, point in ipairs(points or {}) do
        if point.abbreviation == "K" and point.breakpoint == 1000 then return point.fractionDivisor .. "K" .. value end
    end
    return tostring(value)
end
env.AbbreviateNumbers = function(value, options) return SampleValue(value, options and options.breakpointData) end
env.C_StringUtil = { GetDefaultAbbreviationBreakpoints = function() return {} end }
env.C_StringUtil.CreateAbbreviatedNumberFormatter = function()
    return {
        SetBreakpoints = function(self, points) self.points = points end,
        FormatNumber = function(self, value) return SampleValue(value, self.points) end,
    }
end
env.Enum.StatusBarInterpolation = { ExponentialEaseOut = 1 }
env.Ambiguate = function(value) return value end
env.Enum.DamageMeterType = {
    DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5,
    Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9, EnemyDamageTaken = 10,
}
env.Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
env.C_DamageMeter = {
    GetSessionDurationSeconds = function() return 0 end,
    IsDamageMeterAvailable = function() return true end,
    GetCombatSessionFromType = function() return nil end,
    GetCombatSessionFromID = function() return nil end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
Load("MSUF_Suite", {})
local Suite, P, private = env.MSUFSuite, {}, {}
assert(Suite.Database.Initialize(nil))
local config = Suite.Suite.Config("damageMeter")
config.enabled, config.combatTime, config.timer = true, false, false
config.windowCount, config.w3Width = 3, 310
config.w1Width, config.w1Height, config.w1Type, config.w1Session = 260, 170, 10, 1
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
Load("MSUF_Suite_Modules", {})
Load("MSUF_Suite_DamageMeter", private)
local D = private.DamageMeter
D.M.config, D.M.context, D.M.active = config, P.S.NewContext("damageMeter"), true
D.M:Enable()
P.S.started, P.S.states.damageMeter.active = true, true
local ui, paints = nil, 0
local draw = P.S.DamageMeterDrawMenuPreview
P.S.DamageMeterDrawMenuPreview = function(...)
    paints = paints + 1
    assert(paints < 300, "preview entered an unbounded repaint loop")
    return draw(...)
end
local build = P.BuildMeterMenuPreview
P.BuildMeterMenuPreview = function(workspace, ...)
    ui = workspace
    -- Deliver actual size changes, including reentrant layout callbacks. The
    -- generic client widgets otherwise store dimensions without notifications.
    for _, name in ipairs({ "SetSize", "SetHeight", "SetWidth" }) do
        local original = ui.header[name]
        ui.header[name] = function(self, ...)
            local width, height = self:GetWidth(), self:GetHeight()
            original(self, ...)
            if self:GetWidth() ~= width or self:GetHeight() ~= height then
                MenuWorld.FireScript(self, "OnSizeChanged", self:GetWidth(), self:GetHeight())
            end
        end
    end
    return build(workspace, ...)
end
assert(M.Open("suite_damageMeter") ~= false)
mw:RunTimers()
-- The first tab opens on its look page; "For all windows" shows this sample.
if P.DamageMeterLooks.Active() then P.DamageMeterLooks.Leave() end
local preview = assert(ui and ui.meterPreview, "first menu open did not build the preview")
local win = assert(preview.stage.damageMeterMenuPreview, "first menu open skipped the real renderer")
local function Positive(value)
    return type(value) == "number" and value == value and value > 0 and value < math.huge
end
local function Visible()
    assert(ui.ctx.wrapper:IsVisible() and ui.header:IsVisible(), "preview owner is hidden")
    assert(preview.stage:IsVisible() and win.frame:IsVisible(), "real meter sample disappeared")
    assert(preview.targets and #preview.handles > 0, "real sample lacks interactive handles")
    assert(Positive(preview.scale) and Positive(preview.height) and preview.height <= 250.001, "invalid fitted sample geometry")
    assert(preview.stage:GetWidth() >= win.frame:GetWidth(), "stage clips the meter width")
    assert(preview.stage:GetHeight() >= win.frame:GetHeight(), "stage clips the meter height")
    assert(preview.stage:GetWidth() * preview.scale <= preview.availableWidth + .001, "sample exceeds the available width")
    local name, value = win.rows[1].nameText:GetText(), win.rows[1].valueText:GetText()
    assert(win.rows[1]:IsVisible() and type(name) == "string" and #name > 0, "real sample has no visible name")
    assert(type(value) == "string" and #value > 0, "real sample has no value")
    local _, _, _, x, y = win.frame:GetPoint(1)
    assert(x >= 0 and -y >= 0, "meter begins outside its stage")
    assert(x + win.frame:GetWidth() <= win.previewWidth + .001, "meter extends beyond stage right")
    assert(-y + win.frame:GetHeight() <= win.previewHeight + .001, "meter extends beyond stage bottom")
end
Visible()
assert(paints > 0 and preview.selected() == 1, "first open needed a picker change")
assert(not win.timer:IsShown() and not win.sampleTimer, "disabled timer appeared in the initial sample")
do
    local toggle = assert(win.buttons.sessionToggle)
    assert(toggle:IsVisible() and toggle.label:GetText() == "C", "the preview must show the active mode on the toggle")
    toggle:GetScript("OnClick")(toggle)
    assert(win.overall and win.cfgSession == D.SESSION.OVERALL and config.w1Session == D.SESSION.CURRENT,
        "the preview toggle changed the live profile or failed to change its sample")
    assert(toggle.label:GetText() == "O", "the preview toggle did not display Overall")
    toggle:GetScript("OnClick")(toggle)
    assert(not win.overall and win.cfgSession == D.SESSION.CURRENT and toggle.label:GetText() == "C",
        "the preview toggle did not return to Current")
    -- True preview: the toggle is a selectable part whose click still switches the sample's fight,
    -- the button group is a handle on the real cluster, and mouseover-only buttons show on hover.
    local hit = assert(preview.targets.buttons.sessionToggle, "the Current / Overall toggle has no handle")
    assert(hit:IsVisible() and hit.openSample, "the toggle handle is hidden or lost the fight switch")
    hit.openSample(hit)
    assert(win.overall, "a click on the toggle handle did not switch the sample to Overall")
    hit.openSample(hit)
    assert(not win.overall, "a second click did not switch the sample back to Current")
    assert(preview.buttonGroup:IsVisible() and preview.buttonGroup:GetParent() == win.header, "the button group is not on the sample")
    assert(P.SetMany("damageMeter", { headerMouseover = true }) ~= false)
    mw:RunTimers()
    assert(not win.buttons.settings:IsVisible() and not preview.targets.buttons.settings:IsVisible(),
        "mouseover-only header buttons are drawn while the pointer is away")
    P.MeterPreviewLayers.Hover(preview, true)
    assert(win.buttons.settings:IsVisible() and preview.targets.buttons.settings:IsVisible(), "hovering the sample hid the buttons")
    P.MeterPreviewLayers.Hover(preview, false)
    assert(P.SetMany("damageMeter", { headerMouseover = false }) ~= false)
    mw:RunTimers()
    assert(win.buttons.settings:IsVisible(), "the header buttons did not come back")
end
do
    -- The windows are the editor's scope tabs: one tab per active window.
    local shell = P.EditorRegistry.Modules().damageMeter.nav.ui
    local picker = assert(shell and shell.selector, "missing the window tabs")
    local function OpenChoices(count)
        local rows = {}
        local actual = 0
        for index, button in ipairs(picker.buttons) do
            if button:IsShown() then
                -- The leading tab edits settings shared by all windows.
                if index == 1 then
                    assert(button:IsShown(), "missing All windows tab")
                else
                    rows[index - 1] = button
                    actual = actual + 1
                end
            end
        end
        assert(actual == count, ("window picker shows %d choices for %d active slots"):format(actual, count))
        for index = 1, count do assert(rows[index], "missing active window choice " .. index) end
        return rows
    end
    local function Pick(count, index)
        local row = OpenChoices(count)[index]
        row:GetScript("OnClick")(row)
        mw:RunTimers()
        assert(preview.selected() == index and P.DamageMeterWindow.Selected() == index, "menu selection diverged from preview")
        Visible()
    end
    Pick(3, 3)
    assert(win.frame:GetWidth() == 310, "choosing window 3 did not draw its settings")
    assert(P.SetMany("damageMeter", { windowCount = 2 }) ~= false)
    mw:RunTimers()
    assert(preview.selected() == 2, "reduced count left the preview on an inactive window")
    assert(config.w3Width == 310, "reducing window count erased the inactive window settings")
    Pick(2, 1)
    assert(P.SetMany("damageMeter", { windowCount = 3 }) ~= false)
    mw:RunTimers()
    Pick(3, 3)
    assert(win.frame:GetWidth() == 310, "reactivating window 3 did not restore its settings")
    Pick(3, 1)
end
-- A setting's own control in the editor: its row in the inspector (Nav.Reveal), or the parts
-- list's switch of the part it turns on (the floating timer).
local editor = P.EditorRegistry.Modules().damageMeter
local function Control(key)
    if editor.nav.Reveal(key, { quiet = true }) then
        local current = editor.allSettings.Current(editor.nav.ui)
        local row = current and current.rowByKey[key]
        if row and row.widgets[1] then return row.widgets[1] end
    end
    -- The list shows homes (DamageMeterHomesData): a home's row carries the switch of its `switch` part.
    for _, row in ipairs(editor.nav.ui.elementPanel.rows) do
        local part = row.def.part or row.def.base and row.def.base.part
        if part and part.presenceKey == key then return row.switch end
    end
end
local function Click(key)
    local control = Control(key)
    assert(control and control:IsVisible(), "missing visible timer control: " .. key)
    control:GetScript("OnClick")(control, "LeftButton")
    mw:RunTimers()
    Visible()
end
Click("headerTimer")
assert(config.combatTime and win.timer:IsVisible() and win.timer:GetText() == "(1:35)", "master timer did not reach real preview")
Click("timer")
assert(config.timer and win.sampleTimer:IsVisible(), "floating timer did not reach real preview")
local sampleTimer = win.sampleTimer
local function Set(values)
    assert(P.SetMany("damageMeter", values) ~= false)
    mw:RunTimers()
    Visible()
end
do
    local formats = Suite.DamageMeterTimerFormat
    local rules = P.catalog.damageMeter.rules
    for _, key in ipairs({ "headerTimerFormat", "timerFormat" }) do
        local control = Control(key)
        assert(control and control:IsVisible() and P.RuleEnabled("damageMeter", rules[key]), "missing active format choice: " .. key)
    end
    Set({ headerTimerFormat = formats.BRACKETS, timerFormat = formats.BRACES, timerDecimals = true })
    assert(win.timer:GetText() == "[1:35]" and sampleTimer.text:GetText() == "{1:35.0}", "preview ignored independent timer formats")
    -- While the page shows, the floating timer on the screen runs the page's sample clock (Preview.lua).
    -- WoW Forever: the page leaves the screen alone, so that timer stays on the live fight.
    local screen = "1:35.0"
    if flavor == "Forever" then
        D.M.lastDuration, screen = 95.75, "1:35.7"
        Set({ timerKeep = true })
    end
    assert(not D.M.preview == (flavor == "Forever"), "the screen sample ran on the wrong client")
    assert(D.M.timerFrame.text:GetText() == "{" .. screen .. "}", "the screen timer placed tenths outside the selected format")
    Set({ headerTimerFormat = formats.PLAIN, timerFormat = formats.PARENTHESES })
    assert(win.timer:GetText() == "1:35" and sampleTimer.text:GetText() == "(1:35.0)"
        and D.M.timerFrame.text:GetText() == "(" .. screen .. ")", "same-duration format changes left an old string")
    Set({ headerTimerFormat = formats.PARENTHESES, timerFormat = formats.PLAIN, timerDecimals = false, timerKeep = false })
end
local points = { "TOPLEFT", "BOTTOMLEFT", "BOTTOMRIGHT", "TOPLEFT", "TOPRIGHT" }
for _, outside in ipairs({ false, true }) do
    for anchor = 1, 5 do
        Set({ timerAnchor = anchor, headerOutside = outside, timerDockX = 7, timerDockY = 9 })
        assert(win.sampleTimer == sampleTimer and sampleTimer:IsVisible(), "docking replaced or hid the timer")
        local point, relative = sampleTimer:GetPoint(1)
        assert(point == points[anchor], "wrong timer docking point")
        local expected = anchor >= 2 and anchor <= 3 and win.header or win.frame
        assert(relative == expected, "timer is attached to the wrong sample region")
        local x, y = sampleTimer.previewX, sampleTimer.previewY
        local _, _, _, fx, fy = win.frame:GetPoint(1)
        assert(x and y and fx + x >= -.001 and -fy + y >= -.001, "timer begins outside the stage")
        assert(fx + x + sampleTimer:GetWidth() <= win.previewWidth + .001, "timer exceeds stage right")
        assert(-fy + y + sampleTimer:GetHeight() <= win.previewHeight + .001, "timer exceeds stage bottom")
    end
end
Set({ combatTime = false })
assert(not config.combatTime and not win.timer:IsShown() and not sampleTimer:IsShown(), "master timer off left a timer visible")
Click("headerTimer")
assert(win.timer:IsVisible() and sampleTimer:IsVisible(), "master timer could not restore both samples")
local before = paints
M.HideSlashMenuAndMinibar(M.frame)
mw:RunTimers()
assert(not win.frame:IsVisible(), "closing the menu left the sample visible")
ui.refreshPreview()
assert(paints == before, "hidden preview kept painting")
assert(M.Open("suite_damageMeter") ~= false)
mw:RunTimers()
assert(ui.meterPreview == preview and preview.stage.damageMeterMenuPreview == win, "reopen replaced the sample")
Visible()
assert(win.timer:IsVisible() and sampleTimer:IsVisible(), "reopen lost the enabled timer samples")
assert(not preview.stage:GetScript("OnUpdate"), "preview introduced persistent polling")
-- The meter renderer gets a provisional config, with no change to the live
-- style generation. Reuse each sample's pooled spell rows through cancellation.
do
    local liveFill, liveNumber, liveRate = D.SetBar, D.AbbreviateInteger, D.AbbreviateRate
    local draft = {}
    for key, value in pairs(config) do draft[key] = value end
    draft.w1Type, draft.hoverTooltip, draft.detailsFontCustom = 1, true, true
    draft.englishNumbers, draft.englishDecimals, draft.englishKDecimals = true, 0, 2
    draft.smoothFill, draft.percent = Suite.DamageMeterSmoothFill.ON, false
    draft.detailsFont, draft.valuesFont = "Fonts/Details.ttf", "Fonts/Values.ttf"
    draft.valuesFontCustom = true
    local stage = env.CreateFrame("Frame", nil, preview.stage)
    local sample = draw(stage, 1, false, "hover", draft)
    local row, tip = sample.rows[1], sample.sampleTip.rows[1]
    local interpolation
    local write = row.bar.SetValue
    row.bar.SetValue = function(bar, value, mode)
        interpolation = mode
        return write(bar, value, mode)
    end
    for _, fmt in ipairs({ D.VALUE_FORMAT.PARENTHESES, D.VALUE_FORMAT.CUSTOM, D.VALUE_FORMAT.COLUMNS }) do
        draft.numberFormat = fmt
        draw(stage, 1, false, "hover", draft)
        assert(row.valueText:GetText():find("100K", 1, true), "meter values ignored the draft's Thousands choice")
        assert(tip.valueText:GetText():find("100K", 1, true), "tooltip ignored English number formatting")
        assert(tip.nameText:GetFont() == draft.detailsFont, "spell tooltip ignored its provisional font")
        assert(interpolation == env.Enum.StatusBarInterpolation.ExponentialEaseOut, "preview ignored smooth fill")
        assert(row.valueText:GetFont() == draft.valuesFont, "preview ignored its values font")
        if fmt == D.VALUE_FORMAT.COLUMNS then
            assert(row.rateText:GetText():find("100K", 1, true) and row.rateText:GetFont() == draft.valuesFont,
                "columns did not inherit number and font choices")
        end
    end
    draft.totalRow, draft.numberFormat = true, D.VALUE_FORMAT.PARENTHESES
    draw(stage, 1, false, "hover", draft)
    assert(row.class == false and row.valueText:GetText():find("100K", 1, true), "pinned total ignored number format")
    if D.THREAT then
        draft.w1Type = D.THREAT + 1
        draw(stage, 1, false, "hover", draft)
        assert(sample.meterType == D.THREAT and row.valueText:GetText():find("100K", 1, true), "threat ignored number format")
    end
    assert(liveFill == D.SetBar and liveNumber == D.AbbreviateInteger and liveRate == D.AbbreviateRate,
        "an active sample replaced live row handlers")
    draft.w1Type, draft.totalRow = 1, false
    draw(stage, 1, false, "hover")
    assert(interpolation == nil and tip.nameText:GetFont() ~= draft.detailsFont, "cancel left provisional styles")
    sample = draw(stage, 1, true, "details", draft)
    local spell = sample.bdRows[1]
    assert(spell.valueText:GetText():find("100K", 1, true), "breakdown ignored English number formatting")
    draft.englishKDecimals, draft.detailsFont, draft.numberFormat = 1, "Fonts/Next.ttf", D.VALUE_FORMAT.PRIMARY
    draw(stage, 1, true, "details", draft)
    assert(spell.valueText:GetText():match("^10K%d+ %d+%%$") and spell.nameText:GetFont() == draft.detailsFont,
        "breakdown reused a previous choice")
    draw(stage, 1, true, "details")
    assert(not spell.menuStyle and spell.nameText:GetFont() ~= draft.detailsFont, "breakdown retained a provisional style")
    assert(liveFill == D.SetBar and liveNumber == D.AbbreviateInteger and liveRate == D.AbbreviateRate,
        "a sample replaced live row handlers")
    stage:Hide()
end
print("Meter native preview " .. flavor .. ": live window choices, row drafts, timers, anchors, suspension and reopen passed")
