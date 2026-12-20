-- Reuse the real meter's established native-client fixture and runtime
-- budgets; then check the new isolated menu renderer, including Forever.
local root = assert(arg[1])
local originalLoad, private = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
local fixture = arg[2] == "Forever" and "suite_damage_meter_threat_contract.lua" or "suite_damage_meter_contract.lua"
assert(originalLoad(root .. "/tools/tests/" .. fixture))()
loadfile = originalLoad
local S, D = private.Suite, private.DamageMeter
local M = D.M
assert(originalLoad(root .. "/MSUF_Suite_DamageMeter/Preview.lua"))("MSUF_Suite_DamageMeter", private)
M:Disable()
M.active = false
local config, snapshot, windows = S.Config("damageMeter"), {}, {}
for key, value in pairs(config) do snapshot[key] = value end
for key, value in pairs(D.windows) do windows[key] = value end
config.w1Width, config.w1Height = 420, 240
config.w1Type, config.w1Session = D.TYPE.DamageDone + 1, D.SESSION.OVERALL
config.iconStyle = D.ICON.NONE
local stage = CreateFrame("Frame", nil, UIParent)
local preview = assert(S.DamageMeterDrawMenuPreview(stage, 1))
assert(preview.frame:GetWidth() == 420 and preview.frame:GetHeight() == 240, "menu did not draw the whole runtime window")
assert(preview.title.text:find("Overall", 1, true), "preview lost the Overall heading")
assert(not preview.rows[1].icon:IsShown(), "preview ignored Icons=None")
do
    local draft, style, generation = {}, M.style, M.styleGen
    for key, value in pairs(config) do draft[key] = value end
    draft.iconStyle, draft.barTexture = D.ICON.CLASS, "Sample"
    local resolve = S.ResolveTexture
    S.ResolveTexture = function(key, fallback)
        if key == "Sample" then return "SamplePath" end
        return resolve(key, fallback)
    end
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft)
    assert(preview.menuStyle.texture == "SamplePath" and preview.rows[1].icon:IsShown(), "hover did not style the sample")
    assert(M.style == style and M.styleGen == generation and M.style.texture ~= "SamplePath"
        and config.iconStyle == D.ICON.NONE and M.config == config, "hover modified the active meter")
    -- The shared popup edits the same draft for every consecutive hover.
    local resolveFont = S.ResolveFont
    S.ResolveFont = function(key) return key == "Second" and "Fonts\\Second.ttf" or resolveFont(key) end
    draft.font, draft.namesFontCustom, draft.headerFontCustom = "Second", false, false
    draft.iconStyle, draft.w1Session = D.ICON.NONE, D.SESSION.CURRENT
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft)
    assert(preview.title.font[1] == "Fonts\\Second.ttf" and preview.rows[1].nameText.font[1] == "Fonts\\Second.ttf",
        "the second hover did not reach the title and name fonts")
    assert(not preview.rows[1].icon:IsShown() and not preview.overall, "the second hover kept the first row's state")
    draft.combatTime, draft.timer, draft.timerWindow, draft.timerAnchor = true, true, 1, 5
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft, "timerAnchor")
    assert(preview.sampleTimer.points[1][3] == "BOTTOMRIGHT", "timer used the saved dock")
    draft.valueHeat, draft.headerTimer = true, true
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft, "font")
    S.DamageMeterTickMenuPreview(preview, 125.5)
    local header, timer = preview.timer.text, preview.sampleTimer.text.text
    local green = preview.rows[1].valueText.textColor[2]
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft, "font")
    assert(preview.rows[1].valueText.textColor[2] == green, "repainting removed heat tint")
    assert(preview.timer.text == header and preview.sampleTimer.text.text == timer, "font trial reset the sample clocks")
    S.ResolveFont = resolveFont
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(preview.overall and preview.title.font[1] ~= "Fonts\\Second.ttf", "sample did not restore after font hover")
    assert(not preview.menuStyle and not preview.rows[1].icon:IsShown() and not preview.rows[1].menuStyle,
        "leaving the dropdown did not restore the sample")
    S.ResolveTexture = resolve
end
assert(preview.rows[1].valueText.text and preview.rows[1].nameText.text, "runtime row formatter did not paint samples")
do
    local available, contextMenu = C_DamageMeter.GetAvailableCombatSessions, S.ContextMenu
    local choices, refreshes = {}, 0
    C_DamageMeter.GetAvailableCombatSessions = function() error("fight preview queried live sessions") end
    S.ContextMenu = function(owner, generator, win)
        assert(owner == preview.buttons.session and win == preview)
        local descriptions = {
            CreateRadio = function(_, name, checked, choose, data)
                choices[name] = { checked = checked, choose = choose, data = data }
            end,
            CreateDivider = function() end,
        }
        generator(owner, descriptions, win)
    end
    S.DamageMeterOpenPreviewFight(preview, preview.buttons.session, function() refreshes = refreshes + 1 end)
    assert(choices.Overall.checked(choices.Overall.data), "sample ignored the saved fight mode")
    local fight = assert(choices["Fight 1 [0:43]"], "sample fight is missing")
    fight.choose(fight.data)
    assert(preview.sessionID == 1 and preview.buttons.session.label.text == "#" and refreshes == 1,
        "sample fight did not update the preview")
    assert(config.w1Session == D.SESSION.OVERALL, "sample selection saved over the real fight")
    local draft = {}
    for key, value in pairs(config) do draft[key] = value end
    draft.w1Session = D.SESSION.CURRENT
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft, "w1Session")
    assert(not preview.sessionID and not preview.overall)
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(preview.sessionID == 1 and preview.previewDuration == 43, "cancel lost the manually selected sample fight")
    draft.w1Session, draft.w1RoleHealer = config.w1Session, D.TYPE.HealingDone + 2
    S.DamageMeterDrawMenuPreview(stage, 1, false, nil, draft, "w1RoleHealer")
    assert(preview.meterType == D.TYPE.HealingDone and config.w1Type == D.TYPE.DamageDone + 1)
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(preview.meterType == D.TYPE.DamageDone and preview.sessionID == 1)
    choices.Overall.choose(choices.Overall.data)
    S.DamageMeterTogglePreviewSession(preview, function() refreshes = refreshes + 1 end)
    assert(preview.cfgSession == D.SESSION.CURRENT and not preview.sessionID and refreshes == 3
        and config.w1Session == D.SESSION.OVERALL, "the C shortcut must change only the isolated sample")
    S.DamageMeterTogglePreviewSession(preview)
    C_DamageMeter.GetAvailableCombatSessions, S.ContextMenu = available, contextMenu
end
local layouts, layout = 0, D.StyleWindowLayout
D.StyleWindowLayout = function(...) layouts = layouts + 1; return layout(...) end
local gen = M.styleGen
local sinks = { preview.frame, preview.header, preview.title, preview.timer, preview.rows[1], preview.rows[1].nameText, preview.rows[1].valueText }
local methods = { "SetSize", "SetPoint", "ClearAllPoints", "SetText", "SetFont", "SetShown" }
local savedSinks = {}
for i, region in ipairs(sinks) do
    savedSinks[i] = {}
    for _, key in ipairs(methods) do
        savedSinks[i][key] = rawget(region, key)
        region[key] = function() error("warm meter preview wrote a native sink") end
    end
end
local instructions = 0
debug.sethook(function() instructions = instructions + 1 end, "", 1)
for i = 1, 100 do assert(S.DamageMeterDrawMenuPreview(stage, 1) == preview) end
debug.sethook()
assert(instructions < 600000, "warm meter preview exceeded its bounded settings-scan budget")
for i, region in ipairs(sinks) do for _, key in ipairs(methods) do region[key] = savedSinks[i][key] end end
print("Warm meter source budget: " .. instructions .. " instructions / 100 draws, zero layout/text writes")
assert(layouts == 0 and M.styleGen == gen, "warm meter preview restyled or allocated a new window")
config.w1Width = 460
S.DamageMeterDrawMenuPreview(stage, 1)
assert(layouts == 1 and preview.frame:GetWidth() == 460, "settings did not reach the runtime preview")
if D.THREAT then
    config.w1Type = D.THREAT + 1
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(preview.rows[1].valueText.text:find("100%%"), "Threat sample did not use runtime threat formatting")
    assert(not preview.rows[1].icon:IsShown(), "Threat sample ignored Icons=None")
end
-- The menu and live meter use these exact same native layout functions.
config.barsOffsetX, config.barsOffsetY = 7, 9
config.iconOffsetX, config.iconOffsetY = 13, 14
config.nameOffsetX, config.nameOffsetY = 17, 18
config.valueOffsetX, config.valueOffsetY = 23, 24
config.titleOffsetX, config.titleOffsetY = 31, 32
config.buttonsOffsetX, config.buttonsOffsetY = 43, 44
config.headerTimerOffsetX, config.headerTimerOffsetY = 51, 52
config.baseline, config.rank, config.iconStyle = 1, true, D.ICON.SPEC
S.DamageMeterDrawMenuPreview(stage, 1)
local function Point(region, index, x, y, message)
    local point = assert(region.points[index])
    assert(point[4] == x and point[5] == y, message)
end
local row = preview.rows[1]
Point(row, 1, 7, 9, "bar group offset did not reach native rows")
Point(row.icon, 1, 13, 14, "icon offset did not reach native rows")
Point(row.rankText, 1, 20, 19, "names and ranks no longer move together")
Point(row.nameText, 2, -12, -6, "value movement pulled or stretched the name field")
Point(row.valueText, 1, 20, 25, "value offset did not reach native rows")
Point(preview.buttons.settings, 1, 40, 44, "header buttons did not move together")
local targetSlot = preview.buttons.target.configuredShown and 20 or 0
-- A threat window has no Session button: the buttons after it and the timer take its slot.
local sessionSlot = preview.buttons.session.configuredShown and 0 or 20
local shortcutWidth = preview.buttons.sessionToggle.configuredShown and 12 or 0
Point(preview.timer, 1, -34 - targetSlot + sessionSlot - shortcutWidth, 53, "button movement pulled the header timer")
Point(preview.title, 1, 37, 33, "title offset did not reach native header")
Point(preview.title, 2, -91 - targetSlot + sessionSlot - shortcutWidth, 33, "timer movement pulled or stretched the title field")
-- Exercise the actual cold runtime layout after individual editor settings change.
local order = { "settings", "reset", "session", "type" }
if sessionSlot > 0 then table.remove(order, 3) end
if targetSlot > 0 then order[#order + 1] = "target" end
local priorHeight, priorIconSize = config.headerHeight, config.headerIconSize
config.headerHeight, config.headerIconSize = 14, 30
S.DamageMeterDrawMenuPreview(stage, 1)
assert(preview.buttons.session:GetWidth() == 14, "Auto header button size did not respect header height")
config.headerHeight, config.headerIconSize = priorHeight, priorIconSize
S.DamageMeterDrawMenuPreview(stage, 1)
local function CaptureHeader()
    local positions = {}
    for _, kind in ipairs(order) do
        local button, point = preview.buttons[kind], preview.buttons[kind].points[1]
        positions[kind] = { point[2], point[4], point[5], button:GetWidth() }
    end
    for _, kind in ipairs({ "title", "timer" }) do
        local region = preview[kind]
        positions[kind] = { region.points[1][2], region.points[1][4], region.points[1][5], region.font[2] }
    end
    return positions
end
local function Unchanged(before, selected)
    local after = CaptureHeader()
    for kind, values in pairs(before) do
        if kind ~= selected then
            for i, value in ipairs(values) do assert(after[kind][i] == value, "individual header edit pulled a sibling: " .. kind) end
        end
    end
end
for index, kind in ipairs(order) do
    local before = CaptureHeader()
    config[kind .. "OffsetX"], config[kind .. "OffsetY"], config[kind .. "Size"] = 19, -11, 29
    S.DamageMeterDrawMenuPreview(stage, 1)
    local button = preview.buttons[kind]
    assert(button.points[1][2] == preview.header, "header button retains a sibling anchor chain")
    Point(button, 1, 59 - (index - 1) * 20, 33, "individual header offsets did not reach runtime")
    assert(button:GetWidth() == 29 and button:GetHeight() == 29, "individual header size did not reach runtime")
    Unchanged(before, kind)
end
for _, spec in ipairs({ { "title", "titleOffset", "titleSize" }, { "timer", "headerTimerOffset", "headerTimerSize" } }) do
    local kind, prefix, size = unpack(spec)
    local before = CaptureHeader()
    config[prefix .. "X"], config[prefix .. "Y"], config[size] = 27, -13, 21
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(preview[kind].font[2] == 21, "individual header font size did not reach runtime: " .. kind)
    assert(preview[kind].points[1][2] == preview.header, "header text retains a sibling anchor chain")
    assert(preview[kind].points[1][5] == -12, "individual header text offsets did not reach runtime")
    if kind == "title" then assert(preview.title.points[2][5] == -12, "title anchors disagree on the baseline") end
    Unchanged(before, kind)
end
for _, kind in ipairs({ "spell", "tip" }) do
    local detail = D.CreateRow(preview.body, preview, kind)
    D.AnchorRow(detail, preview.body, 1)
    D.StyleRow(detail)
    Point(detail, 1, 0, 0, "meter offsets moved a breakdown row")
    Point(detail.icon, 1, 0, 0, "meter offsets moved a breakdown icon")
    Point(detail.valueText, 1, -3, 1, "meter offsets moved breakdown values")
end
-- Pass 3: the live sample (bars grow once per Update interval), "In a raid" and "Hover a bar".
do
    S.DamageMeterDrawMenuPreview(stage, 1)
    local before = preview.rows[1].valueText.text
    assert(S.DamageMeterTickMenuPreview(preview, 105, 10) == true, "the live sample did not repaint its rows")
    assert(preview.rows[1].valueText.text ~= before, "the sample amounts did not grow: " .. tostring(before))
    assert(S.DamageMeterTickMenuPreview(preview, 105.1, 10.1) == false, "the rows repainted faster than the Update interval")
    config.w1RaidRows = 12
    S.DamageMeterDrawMenuPreview(stage, 1, false, "raid")
    assert(preview.capacity == 12 and #preview.rows >= 12 and preview.rows[12]:IsShown(), "In a raid did not draw the raid rows")
    assert(preview.frame:GetHeight() == (D.WindowHeight(preview)) and not M.inRaid, "In a raid sized the window wrongly or set the raid state")
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(not preview.rows[6] or not preview.rows[6]:IsShown(), "the raid rows stayed after In a raid")
    config.w1RaidRows, config.hoverTooltip = 0, true
    -- A threat window has no hover tooltip (D.ShowTip), so its sample shows none either.
    local threat = config.w1Type
    config.w1Type = D.TYPE.DamageDone + 1
    S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
    assert(preview.tipShown and preview.sampleTip and preview.sampleTip:IsShown(), "Hover a bar did not draw the hover tooltip")
    S.DamageMeterDrawMenuPreview(stage, 1)
    assert(not preview.sampleTip:IsShown(), "the hover tooltip stayed without its sample")
    config.w1Type = threat
end
for key, value in pairs(windows) do assert(D.windows[key] == value and value ~= preview, "menu borrowed a live meter window") end
assert(not M.active and not M.preview, "menu enabled the meter or its live preview mode")
for key, value in pairs(config) do config[key] = snapshot[key] end
D.StyleWindowLayout = layout
print("Meter menu preview: whole runtime window, formatters, Threat, isolation and warm cache passed")
