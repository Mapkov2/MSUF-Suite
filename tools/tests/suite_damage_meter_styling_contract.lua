local root = assert(arg[1])
local load, private = loadfile
loadfile = function(path)
    local chunk = assert(load(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
local fixture = arg[2] == "Forever" and "suite_damage_meter_threat_contract.lua" or "suite_damage_meter_contract.lua"
assert(load(root .. "/tools/tests/" .. fixture))()
loadfile = load
local D, S, M = private.DamageMeter, private.Suite, private.DamageMeter.M
M:Disable()
M.active = false
assert(load(root .. "/MSUF_Suite_DamageMeter/Preview.lua"))("MSUF_Suite_DamageMeter", private)
local c = S.Config("damageMeter")
c.timer, c.headerVisible, c.headerOutside, c.iconSkin = false, true, false, "CUSTOM"
c.w1Width, c.w1Height, c.w1Type, c.w1Session, c.iconStyle = 300, 170, 1, 1, 2
local stage = CreateFrame("Frame", nil, UIParent)
local Region = getmetatable(stage).__index
Region.SetTexture = function(self, path) self.texture = path end
Region.SetVertexColor = function(self, ...) self.vertex = { ... } end
Region.SetShadowColor = function(self, ...) self.shadowColor = { ... } end
local statusTexture = Region.SetStatusBarTexture
Region.SetStatusBarTexture = function(self, path)
    statusTexture(self, path)
    self:GetStatusBarTexture().texture = path
end
local function Draw() return S.DamageMeterDrawMenuPreview(stage, 1) end
local win = Draw()
local row = win.rows[1]
assert(not row.fillBorder or not row.fillBorder.materialEdges, "default style allocated material edges")
assert(not row.rowSeparator and not row.iconSeparator and not win.sampleTimer, "unused decorations allocated regions")
do
    local previousFormat, previousPercent = c.numberFormat, c.percent
    assert(c.showNames and c.showValues and c.showTitle and row.nameText:IsShown() and row.valueHost:IsShown(),
        "default profile lost meter text")
    c.numberFormat, c.percent = D.VALUE_FORMAT.COLUMNS, true
    c.showNames, c.showTitle = false, false
    Draw()
    assert(not row.nameText:IsShown() and row.rankText:IsShown(), "name visibility affected independent ranks")
    assert(row.valueHost:IsShown() and row.rateText:IsShown() and row.percentText:IsShown(), "hiding names affected values")
    assert(not win.title:IsShown() and win.header:IsShown() and win.buttons.type.configuredShown and M.style.headerClock,
        "hiding the title affected header controls or timer")
    c.showNames, c.showValues, c.rank = true, false, false
    Draw()
    assert(row.nameText:IsShown() and not row.rankText:IsShown() and not row.valueHost:IsShown(),
        "hiding values did not hide the common parent of all numeric columns")
    assert(row.nameText.points[2][2] == row.bar, "hidden values still reserve name space")
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    assert(win.bdRows[1].nameText:IsShown() and win.bdRows[1].valueText:IsShown(),
        "main meter visibility leaked into the breakdown")
    c.showNames, c.showValues, c.showTitle, c.rank = nil, nil, nil, true
    Draw()
    assert(win.title:IsShown() and row.nameText:IsShown() and row.valueHost:IsShown()
        and row.rateText:IsShown() and row.percentText:IsShown() and row.nameText.points[2][2] == row.valueText,
        "a legacy profile did not restore text and the column layout")
    c.showNames, c.showValues, c.showTitle = true, true, true
    c.numberFormat, c.percent = previousFormat, previousPercent
    Draw()
end
local vertex = {}
win.bg.SetVertexColor = function(_, ...) vertex = { ... } end
c.bgTextured, c.bgTexture, c.bgColor, c.bgAlpha = true, "", "336699", 40
Draw()
assert(win.bg.texture and vertex[1] == .2 and vertex[4] == .4, "textured background lost tint/opacity")
c.bgTextured = false
Draw()
assert(vertex[1] == 1 and vertex[4] == 1 and win.bg.color[4] == .4, "flat background retained the texture tint")
c.headerTextured, c.headerTexture = true, ""
Draw()
assert(win.headerBg.texture, "header texture did not reach runtime")

c.rowBorderMode, c.rowBorderStyle, c.rowBorderTop, c.rowBorderGap = 3, 2, false, 2
c.borderStyle, c.borderArea, c.borderLeft = 3, 2, false
c.headerOutside, c.borderSize, c.borderGap = true, 16, 8
c.iconBorder, c.iconBorderCustom, c.iconBorderStyle, c.iconBorderSize = true, true, 4, 3
c.iconBorderAlpha, c.iconBorderColor, c.iconBorderGap = 35, "ff0000", 2
Draw()
assert(win.previewWidth >= c.w1Width + 48 and win.previewHeight >= c.w1Height + c.headerHeight + 48,
    "thick external window border is clipped by preview stage")
local material, icon = assert(row.fillBorder.materialEdges), assert(row.iconBorder.materialEdges)
assert(#material == 8 and not material[1]:IsShown() and material[2]:IsShown(), "row edge mask ignored")
assert(not material[5]:IsShown() and material[7]:IsShown(), "material corner did not follow adjacent edges")
assert(not win.edges[1]:IsShown() and not win.border.materialEdges[3]:IsShown(), "solid edge or disabled material edge leaked")
assert(win.borderBox.points[1][2] == win.header, "window border failed to include external header")
assert(row.fillBorder.points[2][2] == row.bar:GetStatusBarTexture(), "filled border does not follow the native fill")
assert(row.fillBorder.points[1][4] == -2 and icon[1].texture:find("Gold", 1, true), "gap or independent icon style lost")
assert(M.style.iconBorder.size == 3 and M.style.iconBorder.alpha == .35 and M.style.iconBorder.r == 1,
    "independent icon width/opacity/color ignored")
local originalWidth = row.bar.GetWidth
row.bar.GetWidth = function() error("secret fill geometry read") end
D.StyleRow(row)
row.bar.GetWidth = originalWidth
assert(row.fillBorder.materialEdges == material and row.iconBorder.materialEdges == icon, "style refresh reallocated border pieces")
c.rowBorderStyle, c.borderStyle, c.rowBorderTop, c.iconBorderCustom = 1, 1, true, false
c.borderSize, c.borderGap = 1, 0
Draw()
assert(not material[2]:IsShown() and row.fillBorder.edges[1]:IsShown(), "material to solid transition leaked edges")
assert(M.style.iconBorder == M.style.rowBorder and not icon[1]:IsShown(), "icon inheritance did not restore")

c.rowSeparators, c.iconSeparator, c.headerSeparator = true, true, true
c.separatorAlpha, c.separatorSize, c.separatorInset = 30, 2, 1
Draw()
local line = assert(row.rowSeparator)
assert(line:IsShown() and line.color[4] == .3 and line:GetHeight() == 2, "row separator style lost")
assert(row.iconSeparator:IsShown() and win.header.separator:IsShown(), "icon/header separators missing")
c.rowSeparators, c.iconSeparator, c.headerSeparator = false, false, false
Draw()
assert(not line:IsShown() and not row.iconSeparator:IsShown() and not win.header.separator:IsShown(), "disabled separators leaked")

c.namesFontCustom, c.valuesFontCustom, c.headerFontCustom, c.detailsFontCustom, c.timerFontCustom = true, true, true, true, true
c.namesOutline, c.valuesOutline, c.headerOutline, c.detailsOutline, c.timerOutline = 3, 4, 2, 1, 5
c.namesRendering, c.valuesRendering, c.headerRendering, c.detailsRendering, c.timerRendering = 1, 1, 1, 1, 1
c.namesFont, c.valuesFont, c.headerFont, c.detailsFont, c.timerFont = "", "", "", "", ""
Draw()
assert(row.nameText.font[3] == "THICKOUTLINE" and row.valueText.font[3] == "", "name/value text styles not independent")
assert(win.title.font[3] == "OUTLINE" and M.style.fonts.details.shadow, "header/details text styles ignored")
local details = D.CreateRow(win.body, win, "tip")
D.StyleRow(details)
assert(details.nameText.font[3] == "" and details.nameText.shadowColor[4] > 0, "details row did not use its font role")
c.breakdownOwnTexture, c.breakdownTexture = true, "Interface\\Buttons\\WHITE8X8"
S.DamageMeterDrawMenuPreview(stage, 1, true)
assert(win.detailsSample and win.panel and win.panel:IsShown() and win.bdRows[1].nameText.shadowColor[4] > 0,
    "detail preview did not use native breakdown painter and font")
assert(win.bdRows[1].bar:GetStatusBarTexture().texture == M.style.breakdownTexture, "detail preview lost its separate texture")
-- "Breakdown open" is the breakdown a click on the top player opens (D.ShowPanel, D.RenderBreakdown):
-- back arrow, the player's name as the title up to the shown Targets tab, Spells active, the player's
-- spells in spell rows, largest first; "Same as bars" paints them with the bar texture.
do
    -- MSUF's texture resolver (S.ResolveTexture) knows the breakdown's own texture.
    MSUF_ResolveStatusbarTextureKey = function(key) return key == "BreakdownSample" and "Interface\\Sample\\Breakdown" or nil end
    c.breakdownTexture = "BreakdownSample"
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    local panel, rows = win.panel, win.bdRows
    local ids = { 12294, 1680, 6343, 772, 6603 }
    assert(panel.title.text == "Player 1" and panel.back:IsShown() and panel.title.points[1][2] == panel.back,
        "the breakdown sample's title is not the top player after the back arrow: " .. tostring(panel.title.text))
    assert(panel.targetsTab:IsShown() and panel.spellsTab:IsShown() and panel.title.points[2][2] == panel.targetsTab
        and panel.spellsTab.text.textColor[1] == M.style.leftR and panel.targetsTab.text.textColor[1] == .6,
        "the breakdown sample has no Targets / Spells tabs with Spells active")
    for i = 1, math.min(#ids, win.capacity - 1) do
        local row = rows[i]
        assert(row:IsShown() and row.kind == "spell" and row.spellID == ids[i] and row.nameText.text == C_Spell.GetSpellName(ids[i])
            and row.icon.texture == C_Spell.GetSpellTexture(ids[i]), "breakdown sample row " .. i .. " is not the spell row")
        assert(i == 1 or row.bar.value < rows[i - 1].bar.value, "the breakdown sample's spells are not largest first")
        assert(row.bar:GetStatusBarTexture().texture == M.style.breakdownTexture, "a breakdown sample row lost the texture")
    end
    assert(M.style.breakdownTexture == "Interface\\Sample\\Breakdown", "the own breakdown texture did not resolve")
    c.breakdownOwnTexture = false
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    assert(rows[1].bar:GetStatusBarTexture().texture == M.style.texture, "Same as bars did not paint the bar texture")
    -- A count-only meter's breakdown counts.
    c.w1Type = D.TYPE.Interrupts + 1
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    assert(rows[1].bar.value == 5 and tostring(rows[1].valueText.text):sub(1, 2) == "5 " and not panel.targetsTab:IsShown()
        and panel.title.points[2][2] == panel, "the Interrupts breakdown sample does not count: " .. tostring(rows[1].valueText.text))
    c.w1Type = 1
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    -- A blocked breakdown hides its tabs, and its title takes their room (a hidden tab kept it: "..").
    D.ShowPanel(win, true)
    assert(not panel.targetsTab:IsShown() and panel.title.points[2][2] == panel and panel.title.points[2][3] == "RIGHT",
        "the title of a breakdown without tabs ends at the hidden Targets tab")
    c.breakdownOwnTexture, c.breakdownTexture, MSUF_ResolveStatusbarTextureKey = true, "Interface\\Buttons\\WHITE8X8", nil
end
S.DamageMeterDrawMenuPreview(stage, 1, false)
assert(not win.panel:IsShown(), "detail sample remained over main rows")
-- Reuse the same panel and tip across hovers, without advancing the live style generation.
do
    c.hoverTooltip = true
    S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
    local draft, gen, savedFont = {}, M.styleGen, win.panel.title.font[1]
    for key, value in pairs(c) do draft[key] = value end
    draft.detailsFont, draft.detailsOutline = "Fonts\\MORPHEUS.TTF", 3
    S.DamageMeterDrawMenuPreview(stage, 1, true, nil, draft)
    for _, label in ipairs({ win.panel.title, win.panel.spellsTab.text, win.panel.targetsTab.text, win.panel.message }) do
        assert(label.font[1] == draft.detailsFont and label.font[3] == "THICKOUTLINE", "breakdown ignored hovered details font")
    end
    assert(win.bdRows[1].nameText.font[1] == draft.detailsFont, "spell rows ignored hovered details font")
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    assert(win.bdRows[1].nameText.font[1] == savedFont, "spell rows retained a hovered font")
    assert(win.panel.title.font[1] == savedFont and win.panel.spellsTab.text.font[3] == "", "breakdown retained a hovered font")
    for anchor = 3, 4 do
        draft.tooltipAnchor = anchor
        S.DamageMeterDrawMenuPreview(stage, 1, false, "hover", draft)
        assert(win.sampleTip.title.font[1] == draft.detailsFont and win.sampleTip.rows[1].nameText.font[1] == draft.detailsFont,
            "tooltip ignored hovered details font")
        local point = win.sampleTip.points[1]
        assert(point[2] == win.frame and point[1] == (anchor == 3 and "TOPRIGHT" or "TOPLEFT"), "hover ignored tooltip position")
    end
    S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
    assert(win.sampleTip.rows[1].nameText.font[1] == savedFont, "tooltip retained a hovered font")
    assert(win.sampleTip.points[1][2] == row and M.styleGen == gen and c.tooltipAnchor == 1 and c.detailsFont == "",
        "tooltip position or saved settings changed after preview")
end
-- Sample players carry the player's realm: Show server names shows it in the rows, the hover
-- tooltip and the breakdown title, the name length acts on the longer name; off, D.Short drops it.
-- WoW Forever's sample players keep the bare name (owner 2026-12-11).
do
    local forever = arg[2] == "Forever"
    local full = forever and "Player 1" or "Player 1-Realm"
    c.hoverTooltip, c.showRealm = true, true
    S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
    local prefix = full .. " - "
    assert(row.nameText.text == full and win.sampleTip.title.text:sub(1, #prefix) == prefix,
        "Show server names did not show the sample's name: " .. tostring(row.nameText.text))
    S.DamageMeterDrawMenuPreview(stage, 1, true)
    assert(win.panel.title.text == full, "the breakdown sample's title lost the name")
    c.nameMaxChars = 10
    S.DamageMeterDrawMenuPreview(stage, 1, false)
    assert(row.nameText.text == (forever and full or "Player 1-R..."),
        "the name length did not act on the sample's name: " .. tostring(row.nameText.text))
    c.nameMaxChars, c.showRealm = 0, false
    S.DamageMeterDrawMenuPreview(stage, 1, false, "hover")
    assert(row.nameText.text == "Player 1" and win.sampleTip.title.text:sub(1, 11) == "Player 1 - ", "the realm showed while off")
    c.hoverTooltip = false
    S.DamageMeterDrawMenuPreview(stage, 1, false)
end
c.namesFontCustom, c.valuesFontCustom, c.rendering = false, false, 1
c.font = "Fonts\\FRIZQT__.TTF"
Draw()
assert(row.nameText.font[1] == M.style.font and row.nameText.font[3] == M.style.outline, "font inheritance did not restore")

c.headerOutside = false
Draw()
local oldCapacity = win.capacity
c.headerOutside, c.headerVisible, c.combatTime, c.headerTimer = false, false, true, true
Draw()
assert(not win.header:IsShown() and win.header:GetHeight() == 0 and win.capacity > oldCapacity, "hidden header kept space")
assert(win.timer.text == "" and not win.buttons.type.configuredShown and not M.style.headerClock, "hidden header retained controls or clock")
c.headerVisible = true
Draw()
assert(win.header:IsShown() and win.capacity == oldCapacity and M.style.headerClock, "header restore lost layout/clock")

c.timer, c.timerAnchor, c.timerWindow, c.timerDockX, c.timerDockY, c.timerAlign = true, 3, 1, 7, 9, 3
Draw()
local timer = assert(win.sampleTimer)
local point = timer.points[1]
assert(win.previewTimerShown and point[1] == "BOTTOMRIGHT" and point[2] == win.header and point[4] == 7 and point[5] == 9,
    "timer sample ignored native corner docking")
assert(win.previewWidth > c.w1Width and win.previewHeight > c.w1Height, "sample clips docked timer")
assert(timer.text.font[3] == "OUTLINE", "floating timer font role missing")
D.windows[1].shown, D.windows[1].faded = true, false
assert(D.TimerAnchorShown(), "visible dock target rejected")
D.StyleTimer()
assert(M.timerFrame.points[1][2] == D.windows[1].header, "live timer not attached to chosen window")
M.forced, M.inCombat, M.lastDuration, c.timerKeep = false, false, 95, true
c.visibility, D.windows[1].hover, D.windows[1].faded = D.VISIBILITY.MOUSEOVER, true, false
D.UpdateTimer()
assert(M.timerFrame:IsShown(), "hovered dock did not show the kept timer")
D.windows[1].hover = false
D.ApplyHover(D.windows[1])
assert(not M.timerFrame:IsShown(), "fading dock left the whole-second timer visible")
D.windows[1].shown = false
D.UpdateTimer()
assert(not D.TimerAnchorShown() and not M.timerFrame:IsShown(), "hidden dock target left a floating timer")
c.timerWindow = 2
Draw()
assert(not win.previewTimerShown and not timer:IsShown(), "different-window timer leaked into sample")
c.timerAnchor, c.timerX, c.timerY = 1, 123, 234
Draw()
D.StyleTimer()
assert(win.previewTimerShown and M.timerFrame.points[1][4] == 123 and M.timerFrame.points[1][5] == 234,
    "undocking lost free screen coordinates or sample")
c.timer = false
Draw()
assert(not timer:IsShown(), "disabled floating timer remained in preview")
local layout = D.StyleWindowLayout
D.StyleWindowLayout = function() error("warm preview restyled") end
for i = 1, 100 do Draw() end
D.StyleWindowLayout = layout
for _, frame in ipairs({ row, row.fillBorder, row.iconBorder, win.border, timer }) do
    assert(not frame:GetScript("OnUpdate") and not frame:GetScript("OnSizeChanged"), "styling introduced Lua tracking")
end
-- Register the real timer mover on a host that offers frame choices.
do
    local api, em = MSUF_EditModeAPI, MSUF_NS.MSUF_EM2
    local mover, reads, marker = nil, 0, CreateFrame("Frame", nil, UIParent)
    local selfKey = "external:msufsuite.damagemeter:timer"
    local targets = { target = { label = "Target" }, [selfKey] = { label = "Timer" } }
    S.UnregisterEditElements("damageMeter")
    MSUF_EditModeAPI = {
        GetCapabilities = function() return { choiceControls = true } end,
        RegisterElement = function(owner, element)
            if owner == "MSUFSuite.damageMeter" and element.id == "timer" then mover = element end
            return true
        end,
    }
    MSUF_NS.MSUF_EM2 = { Registry = {
        All = function() return targets end,
        IsAnchorTarget = function(key) return targets[key] ~= nil end,
        HasAnchors = function() return M.timerFrame.suiteAnchorParent ~= nil end,
        RefreshAnchor = function() end,
        AnchorParent = function(frame, key, point)
            if not key then return UIParent end
            assert(frame == M.timerFrame and key == "target" and point == "CENTER")
            reads = reads + 1
            return marker
        end,
    } }
    c.timer, c.combatTime, c.timerAnchor = true, true, 1
    M:RegisterMovers()
    local picker
    for _, control in ipairs(assert(mover).extraControls) do
        if control.id == "timerFrameAnchor" then picker = control end
    end
    assert(mover.isEnabled() and picker and picker.kind == "choice", "free timer lacks its Edit Mode picker")
    local choices = picker.values()
    assert(#choices == 2 and choices[1].value == "" and choices[2].value == "target", "missing target or self offered")
    assert(picker.set("target") and picker.get() == "target")
    local anchored = M.timerFrame.points[1]
    assert(anchored[2] == marker and anchored[4] == 123 and anchored[5] == 234, "free timer lost its frame or offsets")
    local before, saved = reads, mover.captureState()
    for _ = 1, 50 do D.TimerTick() end
    assert(reads == before, "timer tick resolved the anchor")
    assert(S.SetMany("damageMeter", { timerAnchor = 3, timerWindow = 1 }))
    assert(not mover.isEnabled() and M.timerFrame.points[1][2] == D.windows[1].header and reads == before,
        "docked timer still used its free anchor")
    assert(not M.timerFrame.suiteAnchorParent and picker.get() == "target", "dock did not release and remember the frame")
    assert(S.Set("damageMeter", "timerAnchor", 1))
    anchored = M.timerFrame.points[1]
    assert(mover.isEnabled() and anchored[2] == marker and anchored[4] == 123 and anchored[5] == 234,
        "undocking lost the saved frame or offsets")
    targets.target = nil
    local missing = picker.values()[2]
    assert(missing and missing.disabled and missing.value == "target", "missing saved target was lost")
    assert(mover.resetPosition() and picker.get() == "" and M.timerFrame.points[1][2] == UIParent, "frame reset failed")
    assert(mover.restoreState(saved) and picker.get() == "target", "undo lost the frame choice")
    S.UnregisterEditElements("damageMeter")
    MSUF_EditModeAPI, MSUF_NS.MSUF_EM2 = api, em
end
print("Damage meter styling: surfaces, native fill borders, icon inheritance, separators, font roles, header space, timer docking and warm reuse passed")
