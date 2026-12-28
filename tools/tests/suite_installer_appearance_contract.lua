-- Real Suite installer plus the actually loaded Classic shared UI/skin
-- bridge: cold fallback, provider transitions, late Menu2 and view-only paint.
local root = assert(arg[1], "Suite root required")
local classic = root .. "/../MidnightSimpleUnitFrames-7.0"
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function SameColor(actual, expected, message)
    Check(type(actual) == "table", message .. " is missing")
    for index = 1, 4 do
        Check(math.abs((actual[index] or 1) - (expected[index] or 1)) < 0.00001,
            message .. " differs at " .. index .. ": " .. tostring(actual[index]) .. " / " .. tostring(expected[index]))
    end
end
local function Hex(suite, value)
    local r, g, b = suite.RGB(value)
    return { r, g, b, 1 }
end

-- Body and edge of each state, by the installer's own color names: its palette can change without this test, but no
-- skin and no menu theme may put another color there.
local STATES = {
    window = { "popup", "border" }, action = { "switchOn", "switchOnEdge" }, actionHover = { "switchOnHover", "switchOnEdge" },
    idle = { "pillBase", "borderSoft" }, hover = { "pillHover", "pillEdgeHover" }, chosen = { "pillActive", "pillEdgeActive" },
}
-- A panel of the installer is two fills: the whole of it in the edge color, the body inset by the edge.
local function Painted(suite, panel, state, message)
    local color = suite.InstallerAppearance.RGB
    SameColor(panel.fillColor.color, { color(STATES[state][1]) }, message .. " body")
    SameColor(panel.edgeColor.color, { color(STATES[state][2]) }, message .. " edge")
end

local function Wrap(frame, parent)
    local index = getmetatable(frame).__index
    setmetatable(frame, { __index = function(self, key)
        if key:sub(1, 1) == "_" then return nil end
        return index(self, key)
    end })
    frame.parent, frame.font, frame.events = parent, { "Fonts\\FRIZQT__.TTF", 13, "" }, {}
    local scripts, hooks = {}, {}
    local function Bind(name)
        frame.scripts[name] = function(self, ...)
            if scripts[name] then scripts[name](self, ...) end
            for _, hook in ipairs(hooks[name] or {}) do hook(self, ...) end
        end
    end
    function frame:SetScript(name, callback)
        scripts[name], hooks[name] = callback, nil
        Bind(name)
    end
    function frame:GetScript(name) return scripts[name] end
    function frame:HookScript(name, callback)
        hooks[name] = hooks[name] or {}
        hooks[name][#hooks[name] + 1] = callback
        Bind(name)
    end
    function frame:Show()
        local previous = self.shown
        self.shown = true
        if not previous and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetBackdrop(value) self.backdrop = value end
    function frame:SetColorTexture(...) self.color = { ... } end
    function frame:SetVertexColor(...) self.color = { ... } end
    function frame:SetTextColor(...) self.textColor = { ... } end
    function frame:SetFont(path, size, flags)
        self.font = { path, size, flags }
        return true
    end
    function frame:GetFont() return unpack(self.font) end
    function frame:SetFontObject() end
    function frame:IsEnabled() return self.enabled ~= false end
    function frame:CreateFontString() return Wrap(H.Widget("FontString"), self) end
    function frame:CreateTexture(_, layer, _, sublevel)
        local texture = Wrap(H.Widget("Texture"), self)
        if layer == "BACKGROUND" and sublevel == -8 then self.edgeColor = texture end
        if layer == "BACKGROUND" and sublevel == -7 then self.fillColor = texture end
        return texture
    end
    return frame
end

local function Instrument()
    local made = {}
    for _, name in ipairs({ "After", "NewTimer" }) do
        local start = C_Timer[name]
        C_Timer[name] = function(delay, callback)
            Check(delay == 0, "appearance started a delayed timer")
            return start(delay, callback)
        end
    end
    local function Flush()
        local jobs = #H.timers
        H.RunTimers()
        return jobs
    end
    local create = CreateFrame
    CreateFrame = function(kind, name, parent)
        local frame = Wrap(create(kind, name, parent), parent)
        made[#made + 1] = frame
        return frame
    end
    return function(addon, event)
        event = event or "ADDON_LOADED"
        for _, frame in ipairs(made) do
            if frame.events[event] then frame.scripts.OnEvent(frame, event, addon) end
        end
        Flush()
    end, Flush
end

local function Setup(forever)
    MSUF2, MSUF_UI, MapkoSkin = nil, nil, nil
    MSUF_AddUIThemeListener, MSUF_GetUITheme = nil, nil
    H.skin = nil
    local suite = H.Setup({ root = root, forever = forever })
    local emit, flush = Instrument()
    local loads = 0
    local loadAddon = C_AddOns.LoadAddOn
    C_AddOns.LoadAddOn = function(name)
        loads = loads + 1
        return loadAddon(name)
    end
    return suite, emit, function() return loads end, flush
end

local function SharedUI()
    MSUF_SetFontChecked = function(label, path, size, flags) return label:SetFont(path, size, flags) end
    local dependencies = {
        MSUF_PixelLayoutRegion = function(region) return region end,
        MSUF_SetFontChecked = MSUF_SetFontChecked,
        MSUF_ResolveSafeFontPath = function(path) return path end,
        MSUF_ResolveFontKeyPath = function(path) return path end,
        MSUF_SkinButton = function() end,
    }
    local host = { Translate = function(value) return value end,
        Require = function(name) return assert(dependencies[name], name) end,
        ExportPublic = function(name, value) _G[name] = value end }
    assert(loadfile(classic .. "/MidnightSimpleUnitFrames/Shell/UI/MSUF_Widgets.lua"))(
        "MidnightSimpleUnitFrames", host)
    return host
end

local function SkinProvider(suite, host)
    local enabled, palette, hooks = true, {}, {}
    local fields = { background = "bgColor", popup = "bgColor", input = "bgColor",
        ink = "headerColor", surface = "headerColor", raised = "headerColor", card = "headerColor",
        buttonFill = "headerColor", buttonFillAlt = "headerColor", blue = "headerColor",
        hover = "trackColor", active = "headerColor", rim = "borderColor", border = "borderColor",
        borderSoft = "borderColor", buttonBorder = "borderColor", accent = "barColor",
        accentBright = "barColor", checkmark = "barColor", accentAlt = "barColor",
        text = "leftColor", title = "titleColor", muted = "rightColor", dim = "rightColor", disabled = "rightColor" }
    local surfaces = {}
    local client = { ReleaseAll = function() end }
    function client:SkinFrame(frame, spec)
        surfaces[frame] = { role = spec.role, activeRole = spec.activeRole, active = spec.active }
        return true, "applied"
    end
    function client:SkinButton(frame, spec) return self:SkinFrame(frame, spec) end
    function client:SetActive(frame, active)
        assert(surfaces[frame], "active state before material attachment").active = active
        return true, "applied"
    end
    local api = {
        RegisterAddon = function() return client end,
        IsEnabled = function() return enabled end,
        GetAppearanceSnapshot = function() return {} end,
        GetColor = function(_, key) return unpack((assert(palette[key], key))) end,
        OnAppearanceChanged = function() end,
    }
    hooksecurefunc = function(owner, key, callback)
        Check(owner == api and key == "OnAppearanceChanged", "unexpected shared UI hook")
        hooks[#hooks + 1] = callback
        owner[key] = function(self, ...)
            for _, hook in ipairs(hooks) do hook(self, ...) end
        end
    end
    local engine = { addonName = "MSUF_Suite_Skin", GetAPI = function(major, minor)
        if major == 2 and minor <= 1 then return api end
    end }
    local function SetLook(index, active)
        enabled = active ~= false
        local preset = suite.DamageMeterLookPresets[index]
        for key, field in pairs(fields) do palette[key] = Hex(suite, preset[field]) end
    end
    SetLook(1)
    -- This file is in the core TOC; the unused UIThemeBridge is deliberately absent.
    assert(loadfile(classic .. "/MidnightSimpleUnitFrames/Shell/UI/MSUF_MapkoSkin.lua"))(
        "MidnightSimpleUnitFrames", host)
    return engine, api, SetLook, hooks, surfaces
end

for _, forever in ipairs({ false, true }) do
    local suite, _, loads = Setup(forever)
    Check(suite.Installer.Open(), "older host could not open setup")
    local frame = MSUFSuiteInstallFrame
    Painted(suite, frame.next, "action", "cold action")
    Painted(suite, frame, "window", "cold window")
    local inset = frame.fillColor.point
    Check(rawget(frame, "backdrop") == nil and inset[1] == "BOTTOMRIGHT" and inset[2] == frame and inset[4] == -1 and inset[5] == 1,
        "cold installer has no even one-pixel edge")
    Check(loads() == 0, "appearance loaded an optional addon")
end

do
    local suite, emit, loads, flush = Setup(true)
    local host = SharedUI()
    local FONTS = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway "
    MSUF_DB.general.menuFontKey = FONTS .. "Regular.ttf"
    Check(suite.Installer.Open(), "cold shared UI installer could not open")
    local frame = MSUFSuiteInstallFrame
    local accent = { suite.InstallerAppearance.RGB("accent") }
    Painted(suite, frame, "window", "window with the shared UI")
    Painted(suite, frame.next, "action", "action with the shared UI")
    local function CheckFonts(message)
        for label, font in pairs({ [frame.title] = { "SemiBold.ttf", 22 }, [frame.next.caption] = { "SemiBold.ttf", 15 },
            [frame.status] = { "Regular.ttf", 13 } }) do
            Check(label.font[1] == FONTS .. font[1] and label.font[2] == font[2],
                message .. ": " .. label.font[1] .. " " .. label.font[2])
        end
    end
    CheckFonts("cold installer ignored shared font roles")
    Check(MSUF2 == nil and MSUF_AddUIThemeListener == nil and loads() == 0,
        "cold appearance needed the dormant bridge or loaded Options")
    local installation = suite.RootDB.installation
    local engine, api, setLook, hooks, surfaces = SkinProvider(suite, host)
    emit(nil, "PLAYER_LOGIN")
    MapkoSkin = engine
    emit("MSUF_Suite_Skin")
    Check(host.MenuSkin.IsActive() and #hooks == 2, "late provider did not join both actual bridges once")
    emit("MSUF_Suite_Skin")
    Check(#hooks == 2, "appearance hooks accumulated")
    local refresh, refreshes = suite.InstallerAppearance.Refresh, 0
    suite.InstallerAppearance.Refresh = function()
        refreshes = refreshes + 1
        refresh()
    end
    H.Way(frame, "full") -- the preset step lights the first progress segment; the first page is no step
    for _, index in ipairs({ 1, 2, 3, 1 }) do
        local before = refreshes
        setLook(index)
        api:OnAppearanceChanged("theme", "look")
        api:OnAppearanceChanged("color", "accent")
        Check(flush() == 1, "appearance did not coalesce one native repaint job")
        Check(refreshes > before, "appearance continuation did not run")
        Check(#H.reported == 0, "shared provider repaint raised: " .. tostring(H.reported[1]))
        Check(frame:IsShown(), "provider transition hid the installer")
        Check(not surfaces[frame] and not surfaces[frame.next], "the host skin recolored the installer")
        Painted(suite, frame, "window", "window after a host look change")
        Painted(suite, frame.next, "action", "primary action after a host look change")
        SameColor(frame.progress[1].color, accent, "progress")
    end
    setLook(3, false)
    api:OnAppearanceChanged("adapter", "master")
    flush()
    Check(not host.MenuSkin.IsActive(), "disabled skin still owns the cold palette")
    Painted(suite, frame, "window", "disabled provider fallback")
    -- A late Menu2 must replace the cold accessor; an absent theme is never cached.
    local colors = { popup = { .12, .13, .14, .99 }, panel2 = { .17, .18, .19, .88 },
        pillBase = { .20, .21, .22, .91 }, pillHover = { .30, .31, .32, .95 },
        pillActive = { .40, .41, .42, .96 }, border = { .5, .51, .52, .9 },
        borderSoft = { .6, .61, .62, .7 }, pillEdgeActive = { .8, .7, .3, 1 },
        accent = { .9, .8, .4, 1 }, text = { .9, .91, .92, 1 }, muted = { .7, .71, .72, 1 } }
    MSUF2 = { Theme = { colors = colors,
        ApplyBackdrop = function(panel, fill, edge)
            panel:SetBackdropColor(unpack(fill))
            panel:SetBackdropBorderColor(unpack(edge))
        end,
        StyleFontString = function(label, color, _, role)
            label.role = role
            label:SetTextColor(unpack(color))
        end } }
    host.UI.BindMenu2Theme(MSUF2.Theme)
    emit("MidnightSimpleUnitFrames_Options")
    Painted(suite, frame, "window", "window after a late Menu2")
    Check(frame.title.role == "section" and frame.next.caption.role == "section" and frame.status.role == "body",
        "late Menu2 font roles were not applied")
    CheckFonts("late Menu2 changed the installer's own type sizes")
    frame.next.scripts.OnEnter(frame.next)
    Painted(suite, frame.next, "actionHover", "primary hovered action")
    frame.next.scripts.OnLeave(frame.next)
    Painted(suite, frame.next, "action", "primary after leave")
    -- A chosen tile has an edge twice as wide.
    local function Selected(tile, message)
        Painted(suite, tile, "chosen", message)
        Check(tile.fillColor.point[4] == -2, message .. " has no wide edge")
    end
    local function Idle(tile, message)
        Painted(suite, tile, "idle", message)
        Check(tile.fillColor.point[4] == -1, message .. " kept the wide edge")
    end
    local layout, zoom = frame.blizzard, frame.fullScreen
    Check(frame.preMidnight.chosen and not layout.chosen, "appearance changed the layout selection")
    Selected(frame.preMidnight, "selected layout")
    Idle(layout, "other layout")
    -- The presets explain themselves on the page: pointing at one leaves the game's tooltip to its owner.
    local oldTip = GameTooltip
    GameTooltip = setmetatable({}, { __index = function(_, key) error("a preset touched the tooltip: " .. key) end })
    layout.scripts.OnEnter(layout)
    Painted(suite, layout, "hover", "layout hover")
    layout.scripts.OnLeave(layout)
    Idle(layout, "layout after leave")
    GameTooltip = oldTip
    zoom.scripts.OnEnter(zoom)
    Painted(suite, zoom, "hover", "full screen hover")
    zoom.scripts.OnLeave(zoom)
    Painted(suite, zoom, "idle", "full screen leave")
    frame.modernDark.scripts.OnClick()
    flush()
    local selected, idle = frame.colors[1], frame.colors[2]
    local swatch = selected.swatches[3]
    local previewColor = { unpack(swatch.color) }
    colors.accent[1] = .13
    suite.Installer.Refresh()
    SameColor(swatch.color, previewColor, "profile color swatch after menu accent edit")
    selected.scripts.OnEnter(selected)
    selected.scripts.OnLeave(selected)
    Selected(selected, "selected palette after hover")
    idle.scripts.OnEnter(idle)
    Painted(suite, idle, "hover", "inactive palette hover")
    idle.scripts.OnHide(idle)
    Idle(idle, "hidden palette")
    idle.scripts.OnClick()
    Check(frame.colorChoice == "midnight", "appearance changed the chosen install palette")
    Selected(idle, "newly chosen palette")
    Idle(selected, "palette after another was chosen")
    frame.next.scripts.OnClick()
    frame.next.scripts.OnClick()
    local modules, qol = unpack(frame.moduleTabs)
    qol.scripts.OnEnter(qol)
    qol.scripts.OnLeave(qol)
    Painted(suite, qol, "idle", "inactive tab after leave")
    qol.scripts.OnEnter(qol)
    qol.scripts.OnClick()
    qol.scripts.OnLeave(qol)
    Painted(suite, qol, "chosen", "selected module tab after hover")
    SameColor(qol.bar.color, accent, "module tab marker")
    Check(qol.bar:IsShown() and not modules.bar:IsShown(), "module tab marker did not follow the active group")
    Check(suite.RootDB.installation == installation and installation.status == "pending" and loads() == 1
        and C_AddOns.IsAddOnLoaded("MSUF_Suite_Presets"),
        "appearance changed saved installation state or loaded dependencies")
    Check(#H.reported == 0, "appearance raised through the error boundary")
end

do
    local suite, emit, loads = Setup(true)
    local tint, popup = { .71, .64, .23, 1 }, { .04, .045, .05, .95 }
    -- Older hosts may publish colors plus only the core font renderer.
    -- Unsupported or absent renderer entries use owned chrome instead.
    MSUF_UI = { colors = { popup = popup }, Color = function() return tint end,
        Button = false, ApplyMaterial = "legacy",
        ApplyFontRole = function(label, role) label.role = role end }
    Check(suite.Installer.Open(), "partial older appearance prevented setup")
    local frame = MSUFSuiteInstallFrame
    Painted(suite, frame, "window", "window with a partial older appearance")
    Painted(suite, frame.next, "action", "action with a partial older appearance")
    Check(frame.title.role == "section" and frame.status.role == "body" and frame.title.font[2] == 22,
        "partial older font renderer was not bound")
    local menuPopup = { .11, .12, .13, .98 }
    MSUF2 = { Theme = { colors = { popup = menuPopup }, StyleFontString = function(label, color, _, role)
        label.menuRole = role
        label:SetTextColor(unpack(color))
    end } }
    emit("MidnightSimpleUnitFrames_Options")
    Painted(suite, frame, "window", "window after a late partial Menu2")
    Check(frame.title.menuRole == "section" and frame.status.menuRole == "body" and frame.title.font[2] == 22,
        "late partial Menu2 renderer did not replace core font roles")
    Check(#H.reported == 0 and loads() == 0, "partial appearance raised or loaded dependencies")
end

do
    local suite, emit, _, flush = Setup(false)
    SharedUI()
    local registrations, callback = 0
    local legacy = { OnThemeChanged = function(_, fn) registrations, callback = registrations + 1, fn end }
    MapkoSkin = { GetAPI = function(major) if major == 1 then return legacy end end }
    Check(suite.Installer.Open(), "legacy skin API prevented setup")
    emit("MapkoSkin")
    Check(registrations == 1, "legacy theme listeners accumulated")
    callback()
    flush()
    Check(#H.reported == 0, "legacy theme callback raised")
end
do
    local suite, emit = Setup(false)
    local host = SharedUI()
    Check(suite.Installer.Open(), "Retail dark installer could not open")
    local frame = MSUFSuiteInstallFrame
    Painted(suite, frame, "window", "Retail window")
    host.UI.colors.popup = { .8, .6, .2, 1 }
    emit("MidnightSimpleUnitFrames_Options")
    suite.InstallerAppearance.Refresh()
    Painted(suite, frame, "window", "Retail window after an external palette")
    Painted(suite, frame.next, "action", "Retail action after an external palette")
end
print("installer appearance: " .. checks .. " shared UI/provider/Menu2/state checks passed")
