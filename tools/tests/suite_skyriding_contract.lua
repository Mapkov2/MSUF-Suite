local root = assert(arg[1], "repository root required")
local now, flying, capable, speed = 100, false, false, 0
local charges = {
    [372610] = { currentCharges = 6, maxCharges = 6, cooldownStartTime = 0, cooldownDuration = 0 },
    [425782] = { currentCharges = 3, maxCharges = 3, cooldownStartTime = 0, cooldownDuration = 0 },
}
local cooldown = { startTime = 0, duration = 0 }

local function Widget(parent)
    local w = { shown = true, parent = parent }
    function w:CreateTexture()
        local texture = Widget(self)
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function w:GetStatusBarTexture() self.fill = self.fill or Widget(self) return self.fill end
    function w:SetVertexColor(r,g,b,a) self.vertex = {r,g,b} self.alpha = a end
    function w:SetTexCoord(...) self.uv = {...} end
    function w:SetBlendMode(value) self.blend = value end
    function w:CreateFontString() return Widget(self) end
    function w:GetParent() return self.parent end
    function w:SetFrameStrata(value) self.strata = value end
    function w:SetStatusBarTexture(texture) self.texture = texture end
    function w:SetMinMaxValues(min, max) self.min, self.max = min, max end
    function w:SetStatusBarColor(...) self.barColor = { ... } end
    function w:SetValue(value) self.value = value end
    function w:SetColorTexture(...) self.color = { ... } end
    function w:SetAlpha(value) self.alpha = value end
    function w:SetTexture(value) self.texture = value end
    function w:SetAtlas(value) self.atlas = value end
    function w:SetAllPoints() end
    function w:SetPoint(...) self.point = { ... } end
    function w:ClearAllPoints() end
    function w:SetScale(value) self.scale = value end
    function w:GetEffectiveScale() return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:SetWidth(width) self.width = width end
    function w:SetHeight(height) self.height = height end
    function w:GetHeight() return self.height end
    function w:SetShown(value) self.shown = value end
    function w:IsShown() return self.shown end
    function w:Hide() self.shown = false end
    function w:SetText(value) self.text = value; self.writes = (self.writes or 0) + 1 end
    function w:SetTextColor(...) self.textColor = { ... } end
    function w:SetJustifyH() end
    function w:SetScript(name, callback) self[name] = callback end
    function w:SetFont(path) self.font = path; return true end
    function w:SetShadowColor(...) self.shadowColor = { ... } end
    function w:SetShadowOffset(...) self.shadowOffset = { ... } end
    return w
end

UIParent = Widget()
CreateFrame = function(_, _, parent) return Widget(parent) end
GetTime = function() return now end
C_PlayerInfo = { GetGlidingInfo = function() return flying, capable, speed end }
local chargeReads, cooldownReads = 0, 0
C_Spell = {
    GetSpellCharges = function(id) chargeReads = chargeReads + 1; return charges[id] end,
    GetSpellCooldown = function() cooldownReads = cooldownReads + 1; return cooldown end,
    GetSpellTexture = function() return 12345 end,
}

local events, movers = {}, {}
-- MSUF's media comes from the suite's shared table (NS.MSUFMedia).
local MEDIA = { font = "Interface\\AddOns\\Test\\Media\\MSUF.ttf", barTexture = "Interface\\AddOns\\Test\\Media\\MSUF.tga" }
local suite = { Client = { isForever = false }, ChatLookPresets = {}, MSUFMedia = MEDIA,
    AnchorPoints = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" } }
suite.Suite = { instances = {}, editMode = false }
local S = suite.Suite
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, S)
S.GlobalFontPath = function() return MEDIA.font end
S.Public = function(value) return value ~= "secret" end
-- Readable-number helpers as defined by MSUF_Suite_Modules/Runtime.lua.
S.Number = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.Finite = function(value) return S.Number(value) and value > -math.huge and value < math.huge end
S.Install = function(id, module) assert(id == "skyriding"); S.instances[id] = module end
S.RegisterOwnedMover = function(id, element, spec)
    assert(id == "skyriding" and element == "flight" and spec.xKey == "x")
    movers[element] = spec
    return true
end
S.Config = function(id) return S.instances[id].config end
S.Set = function(id, key, value) S.Config(id)[key] = value; return true end
S.ResolveFont = function(key) return key == "Other font" and "Other.ttf" or nil end
S.ResolveTexture = function(key, fallback) return key == "Other bars" and "Other.tga" or fallback end
S.SetFont = function(label, path, size, flags)
    label:SetFont(path)
    label.fontSize, label.fontFlags = size, flags
end
S.SetStyledFont = function(label, path, size, flags, rendering, shadow, opacity, distance)
    local styled = rendering == 3 and (flags == "" and "SLUG" or "OUTLINE,SLUG")
        or rendering == 2 and (flags == "" and "MONOCHROME" or flags .. ",MONOCHROME") or flags
    S.SetFont(label, path, size, styled)
    local shown = shadow and rendering ~= 3
    label:SetShadowColor(0, 0, 0, shown and (opacity or 100) / 100 or 0)
    label:SetShadowOffset(shown and (distance or 1) or 0, shown and -(distance or 1) or 0)
end
S.Text = function(value) return value end
S.CreateFrame = CreateFrame
S.CreateTexture = function(parent, ...) return parent:CreateTexture(...) end
S.CreateFontString = function(parent, ...) return parent:CreateFontString(...) end
S.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
-- The shared anchor list comes from the core catalog builders.
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", suite)
MSUFSuite = suite
dofile(root .. "/tools/tests/suite_test_support.lua").SquareShape(root, suite)
local private = {}
assert(loadfile(root .. "/MSUF_Suite/Core/QoLCardPalette.lua"))("MSUF_Suite", suite)
assert(loadfile(root .. "/MSUF_Suite/Core/IndicatorLayout.lua"))("MSUF_Suite", suite)
for _, file in ipairs({ "Bootstrap", "Skyriding" }) do
    local path = file == "Skyriding" and arg[2] or nil
    assert(loadfile(path or dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", file) .. ".lua"))("MSUF_Suite_QualityOfLife", private)
end
local module = S.instances.skyriding
module.active = true
module.config = { look = 1, width = 350, scale = 100, point = 5, x = 0, y = -145,
    airborneOnly = false, showSpeed = true, showVigor = true, showSecondWind = true,
    showWhirlingSurge = true, speedMax = 1200, thrillSpeed = 830,
    font = "", fontSize = 11, fontOutline = 1, fontRendering = 3,
    fontShadow = false, fontShadowOpacity = 100, fontShadowDistance = 1,
    barTexture = "", barHeight = 10, rowGap = 0,
    panelColor = "0a1220", panelOpacity = 94, borderColor = "41627a", borderSize = 1,
    trackColor = "102033", trackOpacity = 100, accentColor = "57c7df",
    windColor = "558bdd", thrillColor = "d8b66a", textColor = "f4f7fb", mutedColor = "aab5c2" }
module.context = { Event = function(_, name, callback, combat)
    assert(combat and not events[name])
    events[name] = callback
end, RemoveEvent = function(_, name) events[name] = nil end }
module:Enable()
module:RegisterMovers() -- the controller registers movers after Enable
assert(module.title.fontFlags == "SLUG", "default Skyriding HUD did not use Slug")
assert(module.title.font == MEDIA.font and module.speed.texture == MEDIA.barTexture,
    "the Skyriding HUD did not use MSUF's font and bar texture from NS.MSUFMedia")
assert(movers.flight and events.PLAYER_CAN_GLIDE_CHANGED and events.PLAYER_IS_GLIDING_CHANGED
    and not events.SPELL_UPDATE_CHARGES and not events.SPELL_UPDATE_COOLDOWN,
    "Grounded Skyriding registered global spell events or lost its mover")
assert(movers.flight.quickPosition and not movers.flight.extraControls
    and table.concat(movers.flight.sizeKeys, ",") == "width,barHeight,scale",
    "Skyriding popup omitted coordinates, width, bar height or scale")
-- MSUF Edit Mode's size controls write these keys through S.Set.
S.Set("skyriding", "width", 400)
S.Set("skyriding", "barHeight", 12)
S.Set("skyriding", "scale", 125)
module:Refresh()
assert(module.host.width == 400 and module.speed.height == 12 and module.host.scale == 1.25,
    "Skyriding popup size did not reach runtime")
S.Set("skyriding", "width", 350)
S.Set("skyriding", "barHeight", 10)
S.Set("skyriding", "scale", 100)
module:Refresh()
assert(not module.host:IsShown() and not module.host.OnUpdate, "Grounded HUD remained active")

capable = true
events.PLAYER_CAN_GLIDE_CHANGED()
assert(module.host:IsShown() and not module.host.OnUpdate,
    "Mounted HUD should be visible without a continuous tick when idle")
assert(events.SPELL_UPDATE_CHARGES and events.SPELL_UPDATE_COOLDOWN,
    "Visible Skyriding HUD did not subscribe to spell changes")
assert(module.vigor.label.text == "VIGOR" and module.vigor.count.text == "6/6"
    and module.wind.label.text == "WIND" and module.wind.count.text == "3/3")
do
    local c, parent = module.config, Widget()
    local function CheckGems(view, count)
        local row, right = view.vigor, 0
        assert(view.vigorCount == count)
        for i, pip in ipairs(row.pips) do
            local gem = pip.gem
            assert(gem:IsShown() == (i <= count) and not pip:IsShown())
            if i <= count then
                local center = gem.point[4]
                assert(center - gem.width / 2 >= right, "Vigor gems overlap or cross the left edge")
                right = center + gem.width / 2
                assert(right <= row.width and gem.width > 0 and math.abs(gem.height * 42 - gem.width * 45) < .001,
                    "Vigor gems overflow their row or lose their aspect ratio")
            end
        end
        return row.pips[1].gem.width
    end
    c.width, c.vigorDisplay = 220, 2
    for _, scale in ipairs({ 50, 100, 160 }) do
        c.gemScale = scale
        module:Refresh()
        local width = CheckGems(module, 6)
        S.DrawSkyridingPreview(parent, c, { vigor = 4.5, speed = 760 }, { scale = 1, width = 190, height = 160 })
        assert(CheckGems(parent.suiteFlightPreview, 6) == width and c.gemScale == scale)
        if scale == 50 then assert(width == 21) end
    end
    charges[372610].currentCharges, charges[372610].maxCharges = 2, 2
    events.SPELL_UPDATE_CHARGES()
    assert(math.abs(CheckGems(module, 2) - 67.2) < .001, "capacity change lost the requested gem scale")
    charges[372610].currentCharges, charges[372610].maxCharges = 6, 6
    events.SPELL_UPDATE_CHARGES()
    CheckGems(module, 6)
    c.showWhirlingSurge = false
    module:Refresh()
    CheckGems(module, 6)
    c.showWhirlingSurge, c.width, c.gemScale = true, 350, 100
    module:Refresh()
    assert(CheckGems(module, 6) == 42)
    c.vigorDisplay, c.gemScale = nil, nil
end
module.config.airborneOnly = true
module:Refresh()
assert(not module.host:IsShown() and not events.SPELL_UPDATE_CHARGES and not events.SPELL_UPDATE_COOLDOWN,
    "Airborne-only HUD kept hot listeners while grounded")
module.config.airborneOnly = false
module:Refresh()

flying, speed = true, 70
charges[372610] = { currentCharges = 3, maxCharges = 6, cooldownStartTime = 95, cooldownDuration = 10 }
charges[425782] = { currentCharges = 1, maxCharges = 3, cooldownStartTime = 95, cooldownDuration = 10 }
cooldown = { startTime = 98, duration = 14 }
events.PLAYER_IS_GLIDING_CHANGED()
assert(module.speedText.text == "SPEED" and module.speedValue.text == "1000%" and module.speed.value > 0.8
    and module.state.text == "THRILL SPEED",
    "Flight speed was not read from GetGlidingInfo")
assert(module.vigor.pips[4].value == 0.5 and module.wind.pips[2].value == 0.5,
    "Charge recharge was not displayed")
assert(module.surgeText.text == "12" and module.host.OnUpdate,
    "Whirling Surge countdown or active flight tick missing")
now = 103
local tick, reads, speedWrites = module.host.OnUpdate, chargeReads + cooldownReads, module.speedValue.writes
module.host.OnUpdate(module.host, 0.1)
assert(module.vigor.pips[4].value > 0.5, "Active recharge did not advance")
assert(chargeReads + cooldownReads == reads and module.speedValue.writes == speedWrites,
    "An unchanged flight tick re-read spell data or rewrote unchanged text")
events.SPELL_UPDATE_COOLDOWN()
assert(cooldownReads == reads - chargeReads, "A spell event drew a full update while the tick was running")
module.host.OnUpdate(module.host, 0.1)
assert(cooldownReads == reads - chargeReads + 1, "The next tick did not pick up the invalidated cooldown")
capable = false
events.PLAYER_CAN_GLIDE_CHANGED()
assert(not module.host.OnUpdate, "A hidden HUD kept its flight tick")
capable = true
events.PLAYER_CAN_GLIDE_CHANGED()
assert(module.host.OnUpdate == tick, "Restarting the flight tick allocated a new handler")

-- The minimum HUD width must keep every caption, charge cell and Surge icon
-- inside its own lane, even with the largest supported charge counts.
module.config.width = 220
module:Refresh()
charges[372610] = { currentCharges = 8, maxCharges = 8 }
charges[425782] = { currentCharges = 4, maxCharges = 4 }
events.SPELL_UPDATE_CHARGES()
assert(module.vigor.count.text == "3/6", "A charge event redrew the HUD while the tick was running")
module.host.OnUpdate(module.host, 0.1)
assert(module.vigor.width == 148 and module.wind.width == 148 and module.speed.width == 148)
assert(module.vigor.label.width + module.vigor.count.width <= module.vigor.width
    and module.speedText.width + module.speedValue.width <= module.speed.width,
    "Skyriding captions overlap at minimum width")
for _, row in ipairs({ module.vigor, module.wind }) do
    local last = row == module.vigor and row.pips[8] or row.pips[4]
    assert(last.shown and last.point[4] + last.width <= row.width + 0.001,
        "Skyriding charge cells extend outside their row")
end
assert(module.surge.width == 40 and module.surgeIcon.width == 28 and module.host.height >= 123,
    "Skyriding surge lane or panel height clipped")
module.config.font, module.config.fontSize, module.config.fontOutline = "Other font", 18, 3
module.config.fontRendering = 1
module.config.barTexture, module.config.barHeight, module.config.rowGap = "Other bars", 18, 12
module.config.panelColor, module.config.panelOpacity = "112233", 35
module.config.trackColor, module.config.trackOpacity = "445566", 45
module.config.borderColor, module.config.borderSize = "778899", 2
module.config.accentColor, module.config.windColor = "ff2200", "22ff00"
module.config.thrillColor, module.config.textColor, module.config.mutedColor = "ffff00", "ffffff", "aaaaaa"
module:Refresh()
assert(module.title.font == "Other.ttf" and module.title.fontSize == 18
    and module.title.fontFlags == "THICKOUTLINE" and module.surgeLabel.fontSize == 18
    and module.state.text == "THRILL",
    "Selected font, size and outline were not applied to every HUD label")
assert(module.vigor.pips[1].texture == "Other.tga" and module.speed.texture == "Other.tga"
    and module.vigor.pips[1].height == 18 and module.speed.height == 18
    and module.wind.point[5] == -35 and module.vigor.point[5] == -90,
    "Selected texture, bar height or row spacing did not affect the HUD")
assert(module.panel.alpha == 0.35 and module.speed.track.alpha == 0.45
    and module.edges[1].height == 2 and module.panel.color[1] == 0x11 / 255
    and module.vigor.pips[1].barColor[1] == 1 and module.wind.pips[1].barColor[2] == 1,
    "Panel, track, border or bar colors were not applied independently")
assert(module.vigor.pips[8].point[4] + module.vigor.pips[8].width <= module.vigor.width + 0.001
    and module.host.height >= 210, "Large text and spacing clipped the compact HUD")
module.config.fontRendering, module.config.fontShadow = 2, true
module.config.fontShadowOpacity, module.config.fontShadowDistance = 55, 2
module:Refresh()
assert(module.title.fontFlags == "THICKOUTLINE,MONOCHROME"
    and module.title.shadowColor[4] == 0.55 and module.title.shadowOffset[1] == 2,
    "Skyriding Sharp text or shadow did not reach the HUD")
module.config.fontRendering = 3
module:Refresh()
assert(module.title.fontFlags == "OUTLINE,SLUG" and module.title.shadowColor[4] == 0
    and module.title.shadowOffset[1] == 0, "Skyriding Slug retained a shadow")
module.config.fontSize, module.config.barHeight, module.config.rowGap = 11, 10, 0
module:Refresh()
module.config.showSecondWind, module.config.showVigor, module.config.showSpeed = false, false, false
module:Refresh()
assert(module.host.height == 88 and module.surge.shown
    and not module.speedText.shown and not module.speedValue.shown,
    "Surge-only layout clips the icon or leaves speed text visible")
assert(not events.SPELL_UPDATE_CHARGES and events.SPELL_UPDATE_COOLDOWN,
    "Surge-only HUD listened for unused charge events")
module.config.showSecondWind, module.config.showVigor, module.config.showSpeed = true, true, true
module:Refresh()

charges[372610] = { currentCharges = "secret", maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
module.host.OnUpdate(module.host, 0.1)
assert(module.vigor.count.text == "--" and module.vigor.pips[1].alpha == 0.35,
    "Unknown charges must not be displayed as zero")
-- A restricted read stays pending: readable charges return on the next
-- update without another charge event.
charges[372610] = { currentCharges = 4, maxCharges = 6, cooldownStartTime = now - 5, cooldownDuration = 10 }
module.host.OnUpdate(module.host, 0.1)
assert(module.vigor.count.text == "4/6", "a restricted charge read cleared the pending refresh")
-- An unreadable recharge start has no progress to animate: no 10 Hz tick.
flying = false
cooldown = { startTime = 0, duration = 0 }
charges[372610] = { currentCharges = 3, maxCharges = 6, cooldownStartTime = "secret", cooldownDuration = 10 }
charges[425782] = { currentCharges = 3, maxCharges = 3 }
events.PLAYER_IS_GLIDING_CHANGED()
assert(module.vigor.count.text == "3/6" and not module.host.OnUpdate,
    "an unreadable recharge start kept the 10 Hz tick running")
-- The Whirling Surge cooldown follows the same rule.
charges[372610] = { currentCharges = 6, maxCharges = 6 }
events.PLAYER_IS_GLIDING_CHANGED()
cooldown = "secret"
events.SPELL_UPDATE_COOLDOWN()
assert(module.surgeText.text == "--", "a restricted Surge cooldown was displayed")
cooldown = { startTime = now, duration = 14 }
events.SPELL_UPDATE_CHARGES()
assert(module.surgeText.text == "14", "a restricted Surge read cleared the pending refresh")

flying, capable = false, false
events.PLAYER_CAN_GLIDE_CHANGED()
assert(not module.host:IsShown() and not module.host.OnUpdate,
    "Dismount did not hide the HUD and release its tick")
assert(not events.SPELL_UPDATE_CHARGES and not events.SPELL_UPDATE_COOLDOWN,
    "Dismount retained global spell listeners")
S.editMode = true
module:Refresh()
assert(module.host:IsShown() and module.vigor.count.text == "5/6"
    and not module.host.OnUpdate, "Edit Mode preview did not render safely")
assert(not events.SPELL_UPDATE_CHARGES and not events.SPELL_UPDATE_COOLDOWN,
    "Edit Mode preview retained global spell listeners")
module.config.vigorDisplay, module.config.gemScale, module.config.width = 2, 120, 400
module.config.vigorHeight, module.config.windHeight, module.config.speedHeight = 14, 8, 17
module.config.surgeAutoSize, module.config.surgeSize = false, 42
module.config.speedTextX, module.config.speedTextY = 19, -7
module:Refresh()
assert(module.vigor.pips[1].gem:IsShown() and not module.vigor.pips[1]:IsShown()
    and module.vigor.pips[1].gem.width == 50.4
    and module.vigor.pips[1].gem.border.atlas == "dragonriding_vigor_frame",
    "Blizzard gem variant lost its native atlas or independent scale")
do
    -- Unchanged gems write no atlas or alpha on the next paint.
    local gem, atlasWrites, alphaWrites = module.vigor.pips[1].gem, 0, 0
    local setAtlas, setAlpha, setFillAlpha = gem.fill.SetAtlas, gem.SetAlpha, gem.fill.SetAlpha
    gem.fill.SetAtlas = function(...) atlasWrites = atlasWrites + 1; return setAtlas(...) end
    gem.SetAlpha = function(...) alphaWrites = alphaWrites + 1; return setAlpha(...) end
    gem.fill.SetAlpha = function(...) alphaWrites = alphaWrites + 1; return setFillAlpha(...) end
    assert(gem.fill.atlas == "dragonriding_vigor_fillfull" or gem.fill.atlas == "dragonriding_vigor_fill",
        "the gem fill has no atlas")
    module:Refresh()
    assert(atlasWrites == 0 and alphaWrites == 0, "unchanged gems rewrote their atlas or alpha")
    gem.fill.SetAtlas, gem.SetAlpha, gem.fill.SetAlpha = setAtlas, setAlpha, setFillAlpha
end
assert(module.wind.pips[1].height == 8 and module.speed.height == 17
    and module.surgeIcon.width == 42 and module.speedValue.point[4] == 19
    and module.speedValue.point[5] == -4, "independent flight layout settings were ignored")
module.config.vigorDisplay, module.config.surgeAutoSize, module.config.width = 1, true, 350
module:Refresh()
assert(not module.vigor.pips[1].gem:IsShown() and module.vigor.pips[1]:IsShown()
    and module.vigor.pips[1].height == 14 and math.abs(module.surgeIcon.width - 39.2) < .001,
    "returning to bars retained gems or lost automatic Surge size")
local sounds = 0
SOUNDKIT = { UI_DRAGONRIDING_FULL_NODE = 99 }
PlaySound = function(id) assert(id == 99); sounds = sounds + 1 end
S.editMode = false
flying, capable = false, true
module.config.chargeSound = true
charges[372610] = { currentCharges = 4, maxCharges = 6 }
module:Refresh()
charges[372610] = { currentCharges = 5, maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
events.SPELL_UPDATE_CHARGES()
assert(sounds == 1, "Vigor refill sound duplicated or missed the native charge edge")
charges[372610] = { currentCharges = 3, maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
assert(sounds == 1, "spending Vigor triggered a refill sound")
-- Refill sound still listens and seeds its Vigor baseline while the Vigor row is hidden.
module.config.showVigor, module.config.showSecondWind = false, false
module:Refresh()
assert(events.SPELL_UPDATE_CHARGES ~= nil, "the refill sound lost its charge event with both charge rows hidden")
charges[372610] = { currentCharges = 4, maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
assert(sounds == 2, "Vigor refill sound did not fire with both charge rows hidden")
module.config.showSecondWind = true
module:Refresh()
charges[372610] = { currentCharges = 2, maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
capable = false
events.PLAYER_CAN_GLIDE_CHANGED()
charges[372610] = { currentCharges = 6, maxCharges = 6 }
capable = true
events.PLAYER_CAN_GLIDE_CHANGED()
charges[372610] = { currentCharges = 5, maxCharges = 6 }
events.SPELL_UPDATE_CHARGES()
assert(sounds == 2, "stale hidden Vigor baseline triggered a refill sound on spending after remount")
module.config.chargeSound, module.config.showSecondWind = false, false
module:Refresh()
assert(events.SPELL_UPDATE_CHARGES == nil, "charge listener stayed active without any row or sound consumer")
module.config.showVigor, module.config.showSecondWind = true, true
module:Disable()
assert(not module.host:IsShown() and not module.host.OnUpdate,
    "Disabling the module left its frame or tick active")
-- Suite-created regions go through the shared S.CreateTexture/S.CreateFontString.
local sourceFile = assert(io.open(root .. "/MSUF_Suite_QualityOfLife/Skyriding.lua", "rb"))
local source = sourceFile:read("*a")
sourceFile:close()
assert(not source:find(":CreateTexture%(") and not source:find(":CreateFontString%("),
    "the Skyriding HUD creates regions without S.CreateTexture/S.CreateFontString")
-- Retail and WoW Forever always have the APIs the Skyriding HUD calls.
for _, name in ipairs({ "Skyriding" }) do
    local file = assert(io.open(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", name) .. ".lua", "rb"))
    local source = file:read("*a")
    file:close()
    local guarded = source:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"") or source:match("(C_%w+) and C_%w+%.")
    assert(not guarded, name .. ".lua guards " .. tostring(guarded) .. " as if a client lacked it")
end
-- A disabled live module still supplies the same renderer to the menu. Sample
-- charge/speed sliders read no spell values and start no flight tick or sound.
local config = {}
for key, value in pairs(module.config) do config[key] = value end
local parent, sample = Widget(), { vigor = 2.25, speed = 1000 }
local readCount, cooldownCount, soundCount = chargeReads, cooldownReads, sounds
for style = 1, 2 do
    config.displayStyle = style
    for appearance = 1, 2 do
        config.vigorDisplay = appearance
        local host, width, height = S.DrawSkyridingPreview(parent, config, sample)
        local view = parent.suiteFlightPreview
        assert(host ~= module.host and width == config.width and height > 0)
        assert(host.strata == nil and module.host.strata == "MEDIUM", "menu sample must inherit menu strata")
        assert(view.panel:IsShown() == (style == 1) and view.title:IsShown() == (style == 1))
        assert(view.vigor.count.text == "2/6" and view.vigor.pips[3].value == .25)
        assert(view.speedValue.text == "1000%" and view.speedThrill)
        assert(not host.OnUpdate, "menu sample started a live flight tick")
    end
end
sample.vigor, sample.speed = 6, 0
S.DrawSkyridingPreview(parent, config, sample)
assert(parent.suiteFlightPreview.vigor.count.text == "6/6" and not parent.suiteFlightPreview.speedThrill)
assert(chargeReads == readCount and cooldownReads == cooldownCount and sounds == soundCount)
assert(not module.host:IsShown(), "preview enabled the disabled live HUD")
parent:SetScale(2)
S.DrawSkyridingPreview(parent, config, sample, { scale = .5, width = 200, height = 90 })
local view = parent.suiteFlightPreview
S.TickSkyridingPreview(parent, 0)
local speed, vigor = view.speedValue.text, view.vigor.count.text
S.TickSkyridingPreview(parent, 2.5)
assert(speed ~= view.speedValue.text and vigor ~= view.vigor.count.text, "stationary flight example")
assert(chargeReads == readCount and cooldownReads == cooldownCount and sounds == soundCount)
assert(not view.host.OnUpdate and not module.host:IsShown())
assert(math.abs(view.edges[1].height * view.host:GetEffectiveScale() - config.borderSize) < .001,
    "first fitted flight paint used stale scale for edges")
-- The real material is shared by live pips and the menu-owned flight scene.
-- Native alpha shares the vertex-color lane in this fixture.
suite.HostBridge = { GlossTexture = function() return "existing-gloss.tga" end }
assert(loadfile(root .. "/MSUF_Suite/Core/GlossMaterial.lua"))("MSUF_Suite", suite)
local paintBar, materialCalls = suite.GlossMaterial.Bar, 0
suite.GlossMaterial.Bar = function(...)
    materialCalls = materialCalls + 1
    return paintBar(...)
end
local function Reflections(bar)
    local found = {}
    for _, texture in ipairs(bar.textures or {}) do
        if texture.blend == "ADD" then found[#found+1] = texture end
    end
    return found
end
config.vigorDisplay, config.glossEnabled, config.glossStrength = 1, true, 80
S.DrawSkyridingPreview(parent, config, sample)
view = parent.suiteFlightPreview
local reflections = Reflections(view.vigor.pips[1])
assert(#reflections == 2, "flight preview did not paint the runtime Gloss material")
assert(math.abs(reflections[1].vertex[1]-.8*.65)<.000001 and reflections[1].alpha==1,
    "flight Gloss strength was overwritten by opacity")
assert(#Reflections(view.vigor.pips[8]) == 0, "unused flight pip allocated Gloss regions")
config.glossStrength = 0
S.DrawSkyridingPreview(parent, config, sample)
assert(not reflections[1]:IsShown() and not reflections[2]:IsShown(), "zero strength stayed visible")
config.glossStrength = 40
S.DrawSkyridingPreview(parent, config, sample)
assert(Reflections(view.vigor.pips[1])[1] == reflections[1] and reflections[1]:IsShown(), "restyle replaced reflection")
config.vigorDisplay = 2
S.DrawSkyridingPreview(parent, config, sample)
assert(not reflections[1]:IsShown(), "bar Gloss covered native Vigor gems")
config.vigorDisplay, config.glossEnabled = 1, false
S.DrawSkyridingPreview(parent, config, sample)
assert(not reflections[1]:IsShown(), "disabled Gloss retained a reflection")
local beforeCalls = materialCalls
S.DrawSkyridingPreview(parent, config, sample)
assert(materialCalls == beforeCalls, "never-active disabled material ran again")
module.config = config
config.glossEnabled = true
flying, capable, speed = true, true, 700
-- The controller closes the old context after Disable, removing all its events.
for event in pairs(events) do events[event] = nil end
charges[372610] = { currentCharges = 6, maxCharges = 6 }
charges[425782] = { currentCharges = 3, maxCharges = 3 }
module:Enable()
assert(#Reflections(module.vigor.pips[8]) == 0, "unused live pip allocated a reflection")
charges[372610] = { currentCharges = 8, maxCharges = 8 }
charges[425782] = { currentCharges = 4, maxCharges = 4 }
events.SPELL_UPDATE_CHARGES(module)
now = now + .11
module.host.OnUpdate(module.host, .11)
assert(#Reflections(module.vigor.pips[8]) == 2 and #Reflections(module.wind.pips[4]) == 2,
    "capacity increase left newly visible flight pips without Gloss")
charges[372610] = { currentCharges = 6, maxCharges = 6 }
charges[425782] = { currentCharges = 3, maxCharges = 3 }
events.SPELL_UPDATE_CHARGES(module)
now = now + .11
module.host.OnUpdate(module.host, .11)
assert(not Reflections(module.vigor.pips[8])[1]:IsShown() and not Reflections(module.wind.pips[4])[1]:IsShown(),
    "capacity decrease retained hidden pip reflections")
beforeCalls = materialCalls
for i=1,20 do now=now+.11 if module.host.OnUpdate then module.host.OnUpdate(module.host,.11) end end
assert(materialCalls == beforeCalls, "flight tick ran the material painter")
module:Disable()
print("suite_skyriding_contract: OK (Gloss real material, zero/disable/gems/reuse, no flight-tick work)")
