local _, Suite = ...
-- Stages, per scope (unit frames, group frames), a health bar color mode or
-- Blizzard's own frames instead of MSUF's, separately from the Suite and
-- Skin palettes.
local F = {}
Suite.InstallerFrameColors = F
local choices = {}
local SCOPES = { { "unit", "Unit frames" }, { "group", "Group frames" } }
local MODES = {
    { "profile", "Profile colors" }, { "dark", "Dark mode" }, { "class", "Class colors" },
    { "gradient", "Health gradient" }, { "unified", "Unified" },
}
local UNITS = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena",
    "boss1", "boss2", "boss3", "boss4", "boss5", "arena1", "arena2", "arena3", "arena4", "arena5" }
-- MSUF modes setup does not offer but a profile can hold.
local PALETTE_MODES = { healthclassic = true, classred = true }
local GROUPS = { "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
local cachedSource, cachedPreview
local pickerSession, hookedPicker
local WHITE = "Interface\\Buttons\\WHITE8X8"
local STOPS = { "Low", "Mid", "High" }

local GRADIENT = {
    healthGradientLowR = 1, healthGradientLowG = 0, healthGradientLowB = 0,
    healthGradientMidR = 1, healthGradientMidG = 1, healthGradientMidB = 0,
    healthGradientHighR = 0, healthGradientHighG = 1, healthGradientHighB = 0,
}

local function Valid(mode)
    return mode == "class" or mode == "dark" or mode == "unified" or mode == "gradient"
end

-- MSUF owns the colors of these two modes; an older MSUF does not know them.
local function Palette(mode, class)
    local host = Suite.HostBridge.Namespace()
    local common = type(host) == "table" and host.UFBarTextCommon
    local read = type(common) == "table" and common.HealthBarPalette
    return read and read(mode, class) or nil
end

local function ProfileMode(mode)
    return Valid(mode) or PALETTE_MODES[mode] == true and Palette(mode) ~= nil
end

local function SetGradient(config, previous)
    for key, value in pairs(GRADIENT) do config[key] = previous and (config[key] or previous[key]) or value end
end

local function GlobalMode(general)
    local mode = general and general.barMode
    mode = type(mode) == "string" and string.lower(mode)
    if mode == "gradient" and general.enableHealthGradient == false then return "class" end
    return ProfileMode(mode) and mode or general and general.useClassColors and "class" or "dark"
end

local function UnifiedRGB(frames, scope)
    local general = frames and frames.general or {}
    local group = scope == "group" and frames and frames.gf_party or {}
    return group.gfUnifiedR or general.unifiedBarR or .1, group.gfUnifiedG or general.unifiedBarG or .6,
        group.gfUnifiedB or general.unifiedBarB or .9
end

local function GroupConfig(frames, key)
    local config = frames[key]
    if type(config) == "table" then return config end
    -- Older hosts have no priority group. The other groups share the
    -- global fallback until their own settings have been materialized.
    if key == "gf_priority" then return end
    config = {}
    frames[key] = config
    return config
end

local function RetainGroupModes(copy, newUnitMode, retainUnifiedColor)
    local previous = GlobalMode(copy.general)
    local r, g, b = UnifiedRGB(copy, "unit")
    for _, key in ipairs(GROUPS) do
        local config = GroupConfig(copy, key)
        if config then
            local mode = type(config.gfBarMode) == "string" and string.lower(config.gfBarMode)
            if not ProfileMode(mode) and mode ~= "custom" then
                mode = previous
                config.gfBarMode = mode == "class" and "CLASS" or mode
            end
            if newUnitMode == "gradient" and mode == "gradient" then
                SetGradient(config, copy.general or {})
            elseif retainUnifiedColor and mode == "unified" then
                config.gfUnifiedR, config.gfUnifiedG, config.gfUnifiedB = config.gfUnifiedR or r, config.gfUnifiedG or g,
                    config.gfUnifiedB or b
            end
        end
    end
end

-- MSUF keeps a Blizzard unit frame only with useBlizzardFrame; Blizzard has no
-- pet target frame, so that unit is only switched off. Missing unit tables are
-- left out: the shipped factories carry every unit except pettarget, which
-- MSUF's defaults keep disabled.
local function UseBlizzardUnits(copy)
    for _, key in ipairs(UNITS) do
        local config = copy[key]
        if type(config) == "table" then
            config.enabled = false
            if key ~= "pettarget" then config.useBlizzardFrame = true end
        end
    end
end

-- A disabled MSUF group scope leaves Blizzard's frames alone unless its
-- fallback hides them (NONE, HIDE or false); AUTO follows Blizzard's settings.
local function UseBlizzardGroups(copy)
    for _, key in ipairs(GROUPS) do
        local config = GroupConfig(copy, key)
        if config then
            config.enabled = false
            local fallback = config.blizzardFallbackMode
            if fallback == "NONE" or fallback == "HIDE" or fallback == false then
                config.blizzardFallbackMode = "AUTO"
            end
        end
    end
end

function F.Reset(preview)
    F.ClosePicker()
    choices, cachedSource, cachedPreview = {}, nil, nil
    if preview then
        if Valid(preview.unit) then choices.unit = preview.unit end
        if Valid(preview.group) then choices.group = preview.group end
    end
end

function F.Choices()
    if not next(choices) then return nil end
    return Suite.CopyValue(choices)
end

local function ValidColor(color)
    return color == nil or type(color) == "string" and #color == 6 and color:match("^%x+$") ~= nil
end

local function Choice(mode)
    return mode == nil or mode == "blizzard" or Valid(mode)
end

function F.Apply(frames, modes)
    if type(frames) ~= "table" or type(modes) ~= "table" then return nil end
    if not Choice(modes.unit) or not Choice(modes.group) then return nil end
    if not ValidColor(modes.unitColor) or not ValidColor(modes.groupColor) then return nil end
    local copy = Suite.CopyValue(frames)
    if type(modes.playerCastbar) == "boolean" then
        copy.general = copy.general or {}
        copy.general.castbarPlayerBackend = modes.playerCastbar and "MSUF" or "BLIZZARD"
        copy.general.enablePlayerCastbar = modes.playerCastbar
    end
    if modes.unit == "blizzard" then
        UseBlizzardUnits(copy)
    elseif modes.unit then
        -- Without a group color, GLOBAL groups must keep their effective mode
        -- when the unit choice changes the general fallback used by MSUF's compiler.
        if not Valid(modes.group) then RetainGroupModes(copy, modes.unit, modes.unitColor ~= nil) end
        copy.general = copy.general or {}
        copy.general.barMode = modes.unit
        copy.general.darkMode, copy.general.useClassColors = modes.unit == "dark", modes.unit == "class"
        if modes.unit == "gradient" then
            copy.general.enableHealthGradient = true
            SetGradient(copy.general)
        elseif modes.unit == "unified" and modes.unitColor then
            copy.general.unifiedBarR, copy.general.unifiedBarG, copy.general.unifiedBarB = Suite.RGB(modes.unitColor)
        end
        for _, key in ipairs(UNITS) do
            if type(copy[key]) == "table" then copy[key].healthColorMode = string.upper(modes.unit) end
        end
    end
    if modes.group == "blizzard" then
        UseBlizzardGroups(copy)
    elseif modes.group then
        local r, g, b
        if modes.group == "unified" and modes.groupColor then r, g, b = Suite.RGB(modes.groupColor) end
        for _, key in ipairs(GROUPS) do
            local config = GroupConfig(copy, key)
            if config then
                config.gfBarMode = modes.group == "class" and "CLASS" or modes.group
                if modes.group == "gradient" then SetGradient(config) end
                if r then config.gfUnifiedR, config.gfUnifiedG, config.gfUnifiedB = r, g, b end
            end
        end
    end
    return copy
end

function F.SetPlayerCastbar(value)
    choices.playerCastbar = value
    cachedSource, cachedPreview = nil, nil
end

function F.Preview(frames)
    if not frames or not next(choices) then return frames end
    if cachedSource ~= frames then
        cachedSource, cachedPreview = frames, F.Apply(frames, choices)
    end
    return cachedPreview
end

local function Mode(frames, scope)
    local general = frames and frames.general or {}
    local config = frames and (scope == "group" and frames.gf_party or frames.player)
    local mode = config and (scope == "group" and config.gfBarMode or config.healthColorMode)
    if not mode or mode == "GLOBAL" then mode = GlobalMode(general) end
    return type(mode) == "string" and string.lower(mode) or "dark"
end

local function Hex(r, g, b)
    return string.format("%02x%02x%02x", math.floor(math.max(0, math.min(1, r)) * 255 + .5),
        math.floor(math.max(0, math.min(1, g)) * 255 + .5), math.floor(math.max(0, math.min(1, b)) * 255 + .5))
end

function F.HealthFill(frames, scope, config, sampleReaction, stop)
    local general = frames and frames.general or {}
    local mode
    if scope == "group" then
        mode = Mode(frames, scope)
    else
        config = config or frames and frames.player
        mode = config and config.healthColorMode
        mode = type(mode) == "string" and string.lower(mode)
        if not ProfileMode(mode) then
            mode = GlobalMode(general)
        end
    end
    if mode == "class" then
        local npc = sampleReaction and frames.npcColors and frames.npcColors[sampleReaction]
        if type(npc) == "table" then
            local r, g, b = npc.r or npc[1], npc.g or npc[2], npc.b or npc[3]
            if Suite.Finite(r) and Suite.Finite(g) and Suite.Finite(b) then return Hex(r, g, b) end
        end
        local _, class = UnitClass("player")
        local color = class and C_ClassColor.GetClassColor(class)
        return color and Hex(color.r, color.g, color.b) or "e6ecf2"
    end
    local group = scope == "group" and frames and frames.gf_party or {}
    if mode == "unified" then
        return Hex(UnifiedRGB(frames, scope))
    end
    if mode == "gradient" then
        local key = "healthGradient" .. (stop or "Mid")
        return Hex(group[key .. "R"] or general[key .. "R"] or GRADIENT[key .. "R"],
            group[key .. "G"] or general[key .. "G"] or GRADIENT[key .. "G"],
            group[key .. "B"] or general[key .. "B"] or GRADIENT[key .. "B"])
    end
    if PALETTE_MODES[mode] then
        local palette, key = Palette(mode, (select(2, UnitClass("player")))), "gradient" .. (stop or "Mid")
        return palette and Hex(palette[key .. "R"], palette[key .. "G"], palette[key .. "B"]) or nil
    end
    if mode == "dark" then
        local gray = general.darkBarGray or general.darkBgBrightness or .07
        if gray > 1 then gray = gray / 100 end
        return Hex(group.gfDarkR or general.darkBarR or gray, group.gfDarkG or general.darkBarG or gray,
            group.gfDarkB or general.darkBarB or gray)
    end
end

local function SelectColor(scope, mode, color)
    choices[scope], choices[scope .. "Color"] = mode, color
    cachedSource, cachedPreview = nil, nil
end

local function RestorePickerWindow(picker)
    local session = pickerSession
    if not session or session.picker ~= picker then return end
    pickerSession = nil
    -- Some native button handlers hide the picker before calling their callback.
    C_Timer.After(0, function() session.closed = true end)
    session.window:SetFrameStrata(session.strata)
    if session.window:IsShown() then Suite.Client.ResumeControllerWindow(session.window) end
end

function F.ClosePicker(releasePreview)
    if releasePreview then cachedSource, cachedPreview = nil, nil end
    local session = pickerSession
    if not session then return end
    session.closed = true
    RestorePickerWindow(session.picker)
    if session.picker.cancelFunc == session.cancel and session.picker:IsShown() then
        SelectColor(session.scope, session.mode, session.color)
        session.picker:Hide()
    end
end

local function OpenUnifiedPicker(panel, scope)
    local picker = ColorPickerFrame
    if not picker or not picker.SetupColorPickerAndShow or picker:IsShown() then return end
    if hookedPicker ~= picker then
        picker:HookScript("OnHide", RestorePickerWindow)
        hookedPicker = picker
    end
    local window, staged = panel:GetParent(), choices
    local session = { picker = picker, window = window, strata = window:GetFrameStrata(),
        scope = scope, mode = staged[scope], color = staged[scope .. "Color"] }
    function session.cancel()
        if session.closed or choices ~= staged then return end
        SelectColor(scope, session.mode, session.color)
        Suite.Installer.Refresh()
    end
    local function Pick()
        if session.closed or choices ~= staged then return end
        local r, g, b = picker:GetColorRGB()
        if not (Suite.Finite(r) and Suite.Finite(g) and Suite.Finite(b)) then return end
        SelectColor(scope, "unified", Hex(r, g, b))
        Suite.Installer.Refresh()
    end
    local r, g, b = UnifiedRGB(panel.frameColorFrames, scope)
    SelectColor(scope, "unified", Hex(r, g, b))
    pickerSession = session
    window:SetFrameStrata("HIGH")
    picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = Pick, cancelFunc = session.cancel })
    Suite.Installer.Refresh()
end

function F.Build(panel)
    local A = Suite.InstallerAppearance
    local window = panel:GetParent()
    panel.frameColors = {}
    for index, scope in ipairs(SCOPES) do
        local key = scope[1]
        local top = 274 - (index - 1) * 90
        local row = { scope = key, buttons = {}, swatches = {} }
        row.label = A.Label(window, "GameFontNormal", 36, top - 442, 136, 24)
        row.label:SetText(Suite.Text(scope[2]))
        -- Blizzard's own frames are no health bar color: a separate switch on the row's title line.
        row.blizzard = A.Button(window, 176, top + 34, 290, "", function()
            F.ClosePicker()
            SelectColor(key, choices[key] ~= "blizzard" and "blizzard" or nil)
            Suite.Installer.Refresh()
        end)
        row.blizzard:SetHeight(24)
        row.blizzard.caption:SetSize(282, 24)
        row.blizzard.caption:SetFontObject("GameFontHighlightSmall")
        for slot = 1, 3 do
            local sample = window:CreateTexture(nil, "ARTWORK")
            sample:SetTexture(WHITE)
            sample:SetSize(22, 10)
            sample:SetPoint("TOPLEFT", row.label, "TOPLEFT", 436 + (slot - 1) * 24, -4)
            row.swatches[slot] = sample
        end
        for slot, mode in ipairs(MODES) do
            local value = mode[1]
            local button = A.Button(window, 36 + (slot - 1) * 103, top, 96,
                Suite.Text(mode[2]), function()
                    if value == "unified" then
                        OpenUnifiedPicker(panel, key)
                    else
                        F.ClosePicker()
                        SelectColor(key, value ~= "profile" and value or nil)
                        Suite.Installer.Refresh()
                    end
                end)
            button.mode = value
            button.caption:SetSize(90, 28)
            row.buttons[slot] = button
        end
        panel.frameColors[index] = row
    end
    panel.frameColorHint = A.Label(window, "GameFontHighlightSmall", 36, -365, 508, 32)
end

function F.Label(scope)
    local value = choices[scope] or "profile"
    if value == "blizzard" then return Suite.Text("Blizzard's own frames") end
    for _, mode in ipairs(MODES) do
        if mode[1] == value then return Suite.Text(mode[2]) end
    end
end

-- plan: the installer's sentence on what Install does with the current choice.
function F.Show(panel, shown, plan, frames)
    if not shown then F.ClosePicker() end
    panel.frameColorFrames = shown and frames or nil
    for _, row in ipairs(panel.frameColors) do
        row.label:SetShown(shown)
        local mode = shown and Mode(frames, row.scope)
        local gradient = mode == "gradient" or PALETTE_MODES[mode]
        local blizzard = choices[row.scope] == "blizzard"
        for index, stop in ipairs(STOPS) do
            local swatch = row.swatches[index]
            swatch:SetShown(shown and not blizzard and (gradient or index == 3))
            if shown then swatch:SetVertexColor(Suite.RGB(F.HealthFill(frames, row.scope, nil, nil, stop) or "e6ecf2")) end
        end
        row.blizzard:SetShown(shown)
        row.blizzard.caption:SetText(Suite.Text("Blizzard's own frames instead of MSUF: %s")
            :format(blizzard and Suite.Text("On") or Suite.Text("Off")))
        Suite.InstallerAppearance.Style(row.blizzard, blizzard)
        -- Colors do not apply while Blizzard draws the frames; picking one turns the switch off.
        for _, button in ipairs(row.buttons) do
            button:SetShown(shown)
            button:SetAlpha(blizzard and .45 or 1)
            Suite.InstallerAppearance.Style(button, button.mode == (choices[row.scope] or "profile"))
        end
    end
    panel.frameColorHint:SetText(plan or "")
    panel.frameColorHint:SetShown(shown)
end
