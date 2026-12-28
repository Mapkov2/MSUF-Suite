local _, Suite = ...
-- Stages, per scope (unit frames, group frames), a health bar color mode or
-- Blizzard's own frames instead of MSUF's, separately from the Suite and
-- Skin palettes.
local F = {}
Suite.InstallerFrameColors = F
local choices = {}
local SCOPES = { { "unit", "Unit frames" }, { "group", "Group frames" } }
-- The order and names of the health bar tiles in the MSUF menu, between the preset's own colors and Blizzard's frames.
local MODES = {
    { "profile", "As in preset", "These frames keep the colors of the preset." },
    { "class", "Class color", "Every bar takes the class color of its player." },
    { "unified", "One color", "Every bar has the same color." },
    { "dark", "Dark", "Dark bars that keep the focus on names and numbers." },
    { "gradient", "By health", "The color changes as health drops." },
    { "healthclassic", "Green to red", "Green at full health, yellow at half, red at zero." },
    { "classred", "Class to red", "Class color fades to red. Red classes pass through yellow." },
    { "blizzard", "Blizzard's frames", "Blizzard draws these frames. MSUF turns its own off." },
}
local PALETTE_MODES = { healthclassic = true, classred = true }
local BLIZZARD_SAMPLE = { .1, .72, .1 }
local SWATCHES = { "2b7cc4", "2f9e8f", "3f9a48", "c9a227", "c4642d", "b23a3a", "7d5fc4", "7b828b" }
local UNITS = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena",
    "boss1", "boss2", "boss3", "boss4", "boss5", "arena1", "arena2", "arena3", "arena4", "arena5" }
local GROUPS = { "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
local cachedSource, cachedPreview
local pickerSession, hookedPicker
local WHITE = "Interface\\Buttons\\WHITE8X8"

local GRADIENT = {
    healthGradientLowR = 1, healthGradientLowG = 0, healthGradientLowB = 0,
    healthGradientMidR = 1, healthGradientMidG = 1, healthGradientMidB = 0,
    healthGradientHighR = 0, healthGradientHighG = 1, healthGradientHighB = 0,
}

-- Two of the modes read their colors from MSUF; an older MSUF does not know them.
local function Palette(mode, class)
    local host = Suite.HostBridge.Namespace()
    local common = type(host) == "table" and host.UFBarTextCommon
    local read = type(common) == "table" and common.HealthBarPalette
    return read and read(mode, class) or nil
end

local function Valid(mode)
    return mode == "class" or mode == "dark" or mode == "unified" or mode == "gradient"
        or PALETTE_MODES[mode] == true and Palette(mode) ~= nil
end

-- The setup's gradient has the very colors of Green to red: only an MSUF without that mode offers it.
local function Offered(mode)
    if mode == "gradient" and Valid("healthclassic") then return "healthclassic" end
    return Valid(mode) and mode or nil
end

local function SetGradient(config, previous)
    for key, value in pairs(GRADIENT) do config[key] = previous and (config[key] or previous[key]) or value end
end

local function GlobalMode(general)
    local mode = general and general.barMode
    mode = type(mode) == "string" and string.lower(mode)
    if mode == "gradient" and general.enableHealthGradient == false then return "class" end
    return Valid(mode) and mode or general and general.useClassColors and "class" or "dark"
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
            if not Valid(mode) and mode ~= "custom" then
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
    if preview then choices.unit, choices.group = Offered(preview.unit), Offered(preview.group) end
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
                config.gfBarMode = (modes.group == "class" or PALETTE_MODES[modes.group]) and string.upper(modes.group) or modes.group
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
        if not Valid(mode) then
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
    if mode == "custom" then
        return Hex(group.healthCustomR or .2, group.healthCustomG or .8, group.healthCustomB or .2)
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
    if not session.closed then
        C_Timer.After(0, function()
            session.closed = true
            if not session.timer then return end
            -- The color picked last is drawn now: nothing is dragged any more.
            session.timer:Cancel()
            session.timer = nil
            if not Suite.InCombat() then Suite.Installer.Refresh() end
        end)
    end
    -- Combat closes the window too: the next opening puts it back on its own layer (A.Fit).
    if Suite.InCombat() then return end
    session.window:SetFrameStrata(Suite.InstallerAppearance.STRATA)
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

-- The picker sends a color for every pixel of a drag: its own tile follows at once, the scene when the drag rests.
local function PaintLater(session)
    if session.timer then session.timer:Cancel() end
    session.timer = C_Timer.NewTimer(.12, function()
        session.timer = nil
        if not session.closed and not Suite.InCombat() then Suite.Installer.Refresh() end
    end)
end

local function OpenUnifiedPicker(panel, scope)
    if Suite.InCombat() then return end
    local picker = ColorPickerFrame
    if not picker or not picker.SetupColorPickerAndShow or picker:IsShown() then return end
    if hookedPicker ~= picker then
        picker:HookScript("OnHide", RestorePickerWindow)
        hookedPicker = picker
    end
    local window, staged = panel:GetParent(), choices
    local session = { picker = picker, window = window, scope = scope, mode = staged[scope], color = staged[scope .. "Color"] }
    function session.cancel()
        if session.closed or choices ~= staged then return end
        SelectColor(scope, session.mode, session.color)
        if not Suite.InCombat() then Suite.Installer.Refresh() end
    end
    local function Pick()
        if session.closed or choices ~= staged or Suite.InCombat() then return end
        local r, g, b = picker:GetColorRGB()
        if not (Suite.Finite(r) and Suite.Finite(g) and Suite.Finite(b)) then return end
        local color = Hex(r, g, b)
        if staged[scope] == "unified" and staged[scope .. "Color"] == color then return end
        SelectColor(scope, "unified", color)
        F.PaintSample(panel, scope, color)
        PaintLater(session)
    end
    local r, g, b = UnifiedRGB(panel.frameColorFrames, scope)
    SelectColor(scope, "unified", Hex(r, g, b))
    pickerSession = session
    window:SetFrameStrata("HIGH")
    picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = Pick, cancelFunc = session.cancel })
    Suite.Installer.Refresh()
end

------------------------------------------------------------------ the page
local function Bar(tile, left, right)
    local bar = tile:CreateTexture(nil, "ARTWORK")
    bar:SetTexture(WHITE)
    bar:SetPoint("TOPLEFT", tile, "TOPLEFT", left, -6)
    bar:SetSize(right - left, 24)
    return bar
end

-- from and to: the colors at both ends; one color paints the bar evenly.
local function Fade(bar, from, to)
    to = to or from
    bar:SetGradient("HORIZONTAL", CreateColor(from[1], from[2], from[3], 1), CreateColor(to[1], to[2], to[3], 1))
end

local function Pair(hex) return { Suite.RGB(hex) } end

-- One health bar in the colors of a mode, drawn like the tiles of the MSUF menu.
local function Sample(tile, mode, frames, scope)
    local low, mid, high, rest
    if mode == "blizzard" then
        mid = BLIZZARD_SAMPLE
    elseif mode == "gradient" or PALETTE_MODES[mode] then
        low, mid, high = Pair(F.HealthFill(frames, scope, nil, nil, "Low")), Pair(F.HealthFill(frames, scope, nil, nil, "Mid")),
            Pair(F.HealthFill(frames, scope, nil, nil, "High"))
    else
        mid = Pair(F.HealthFill(frames, scope) or "7b828b")
        rest = mode == "dark" and { mid[1] * .5, mid[2] * .5, mid[3] * .5 }
    end
    Fade(tile.low, low or mid, mid)
    Fade(tile.high, mid, high or mid)
    tile.rest:SetShown(rest ~= nil and rest ~= false)
    if rest then Fade(tile.rest, rest) end
end

-- A mode's sample does not follow the staged choice: each tile shows what a click on it would give.
local function Tried(frames, scope, mode)
    local general = frames and frames.general or {}
    local config = scope == "group" and frames and frames.gf_party or {}
    if mode == "gradient" then
        return { general = GRADIENT, gf_party = { gfBarMode = "gradient" }, player = { healthColorMode = "gradient" } }
    end
    return { general = general, player = { healthColorMode = mode },
        gf_party = setmetatable({ gfBarMode = mode }, { __index = config }) }
end

function F.PaintSample(panel, scope, color)
    for _, row in ipairs(panel.frameColors) do
        if row.scope == scope then
            for _, tile in ipairs(row.buttons) do
                if tile.mode == "unified" then
                    Fade(tile.low, Pair(color))
                    Fade(tile.high, Pair(color))
                end
            end
        end
    end
end

local function Pressed(panel, scope, mode)
    F.ClosePicker()
    panel.frameColorScope = scope
    SelectColor(scope, mode ~= "profile" and mode or nil, mode == "unified" and choices[scope .. "Color"] or nil)
    Suite.Installer.Refresh()
end

local function BuildScope(panel, page, scope, y)
    local A, key = Suite.InstallerAppearance, scope[1]
    local row = { scope = key, buttons = {} }
    row.label = A.Text(page, 15, A.PAD, y, A.CONTENT, 20)
    row.label:SetText(Suite.Text(scope[2]))
    for _, mode in ipairs(MODES) do
        local value = mode[1]
        if value == "profile" or value == "blizzard" or Offered(value) == value then
            local slot = #row.buttons
            local tile = A.Tile(page, A.PAD + (slot % 4) * 99, y + 26 + math.floor(slot / 4) * 81, 95, 77,
                function() Pressed(panel, key, value) end)
            tile.mode = value
            tile.low, tile.high, tile.rest = Bar(tile, 6, 48), Bar(tile, 48, 89), Bar(tile, 72, 89)
            tile.rest:SetDrawLayer("ARTWORK", 1)
            tile.caption = A.Text(tile, 13, 3, 34, 89, 38, "soft")
            tile.caption:SetJustifyH("CENTER")
            tile.caption:SetJustifyV("MIDDLE")
            tile.caption:SetText(Suite.Text(mode[2]))
            row.buttons[slot + 1], row[value] = tile, tile
        end
    end
    return row
end

-- panel: the live preview the colors apply to; page: the installer page holding the tiles and the color row.
function F.Build(panel, page)
    local A = Suite.InstallerAppearance
    panel.frameColorPage, panel.frameColorScope = page, "unit"
    panel.frameColors = { BuildScope(panel, page, SCOPES[1], 146), BuildScope(panel, page, SCOPES[2], 340) }
    local x, y = A.RAIL + A.PAD, A.DOCK + 50
    page.swatches = {}
    for index, hex in ipairs(SWATCHES) do
        local swatch = A.Tile(page, x + (index - 1) * 48, y, 40, 28, function()
            F.ClosePicker()
            SelectColor(panel.frameColorScope, "unified", hex)
            Suite.Installer.Refresh()
        end)
        swatch.hex, swatch.art = hex, swatch:CreateTexture(nil, "ARTWORK")
        swatch.art:SetPoint("TOPLEFT", swatch, "TOPLEFT", 3, -3)
        swatch.art:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -3, 3)
        swatch.art:SetColorTexture(Suite.RGB(hex))
        page.swatches[index] = swatch
    end
    page.pick = A.Action(page, x, y + 34, 240, 24, Suite.Text("Pick another color"), function()
        OpenUnifiedPicker(panel, panel.frameColorScope)
    end, "link")
    page.near = A.Segments(page, 908, A.DOCK + 18, 308, { Suite.Text("Frames"), Suite.Text("Whole screen") }, function(index)
        panel.frameColorsNear = index == 1
        Suite.Installer.Refresh()
    end)
    page.reset = A.Action(page, 908, A.DOCK + 62, 308, 24, Suite.Text("Reset colors"), function()
        F.ClosePicker()
        for _, scope in ipairs(SCOPES) do SelectColor(scope[1]) end
        Suite.Installer.Refresh()
    end, "link")
    panel.frameColorsNear = true
end

local function Entry(value)
    for _, mode in ipairs(MODES) do if mode[1] == value then return mode end end
end

-- keep: the player's own frames stay, so the unchanged colors are theirs and not the preset's.
local function Name(mode, keep) return Suite.Text(mode[1] == "profile" and keep and "As now" or mode[2]) end

function F.Label(scope, keep) return Name(Entry(choices[scope] or "profile"), keep) end

function F.Changed() return choices.unit ~= nil or choices.group ~= nil end

-- frames: the ones the preview shows, staged colors included; preset: the same frames without them.
-- -> title and text of the dock
function F.Paint(panel, frames, preset, keep)
    local A, page, scope = Suite.InstallerAppearance, panel.frameColorPage, panel.frameColorScope
    panel.frameColorFrames = frames
    for _, row in ipairs(panel.frameColors) do
        local chosen = choices[row.scope] or "profile"
        for _, tile in ipairs(row.buttons) do
            local value = tile.mode
            local color = value == "unified" and chosen == "unified" and choices[row.scope .. "Color"]
            if value == "profile" then Sample(tile, Mode(preset, row.scope), preset, row.scope)
            else Sample(tile, value, Tried(preset, row.scope, value), row.scope) end
            if color then
                Fade(tile.low, Pair(color))
                Fade(tile.high, Pair(color))
            end
            A.Style(tile, value == chosen)
            if value == "profile" then tile.caption:SetText(Name(MODES[1], keep)) end
            A.Tone(tile.caption, value == chosen and "text" or "soft")
        end
    end
    local one = choices[scope] == "unified"
    local color = one and Hex(UnifiedRGB(frames, scope))
    for _, swatch in ipairs(page.swatches) do
        swatch:SetShown(one)
        A.Style(swatch, swatch.hex == color)
    end
    page.pick:SetShown(one)
    A.Choose(page.near, panel.frameColorsNear and 1 or 2)
    A.Enable(page.reset, F.Changed())
    local mode = Entry(choices[scope] or "profile")
    local text = mode[1] == "profile" and keep and "These frames keep the colors they have now." or mode[3]
    return Suite.Text(scope == "unit" and "Unit frames" or "Group frames") .. ": " .. Name(mode, keep), not one and Suite.Text(text) or ""
end

function F.Leave(panel)
    F.ClosePicker()
    panel.frameColorFrames = nil
end
