-- DataTexts preview geometry (pattern v2, owner rule 3: geometry is edited in the preview, never
-- with a slider or an inspector number field). On the real page (menu fixture): the shared grips
-- (Menu/PreviewResize.lua) sit on the element the inspector selected and write the stored keys of
-- the scope in one write (a bar's own keys on its tab, shared keys on All bars); a full-screen bar
-- keeps its length; a vertical bar swaps the axes; a place's width share has edge grips; the text
-- size has a grip; the exact values sit in the selection bar's fields; the Layer chip opens the
-- layer popup; no geometry key has a slider row.
local root = assert(arg[1]):gsub("\\", "/")
arg[4] = "fixture"
local F = dofile(root .. "/tools/tests/suite_menu_geometry_contract.lua")
local M, P, mw = F.M, F.P, F.mw
local PAGE, ID = "suite_dataTexts", "dataTexts"
local mod = assert(P.EditorRegistry.Modules()[ID], "DataTexts has no editor module")
local config = P.S.Config(ID)
config.barIds = "1,2"
-- The text must stand on its own with source names and icons disabled.
local sampleStyle = P.Suite.DataTextEffectiveStyle(config, 1)
sampleStyle.showLabels, sampleStyle.sourceIcons = false, false
for _, source in ipairs(P.Suite.DataTextSourceKeys) do
    if source and source ~= "compass" then
        local text = P.DataTextsPreviewData.Text(source, sampleStyle, config, "bar1Slot1")
        assert(text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):find("%S"), "empty sample for " .. source)
    end
end
assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local ui = assert(M.cache[PAGE] and mod.nav.ui, "the DataTexts editor did not attach")
assert(ui.preview and ui.dataTextGrips, "the DataTexts preview has no resize grips")
-- The default camera shows the entire representative bar, including bars sized to the screen.
do
    local first = { bar1Enabled = config.bar1Enabled, bar1FullScreen = config.bar1FullScreen, bar1OwnStyle = config.bar1OwnStyle }
    P.S.SetMany(ID, { bar1Enabled = true, bar1FullScreen = true, bar1OwnStyle = false })
    mod.adapter.SetScope("allBars")
    mw:RunTimers(200)
    local view = mod.nav.ui.preview
    view:Refresh()
    assert(view.sample:IsVisible() and view.sampleWidth * view.fit <= view.viewWidth + 1,
        "All bars cropped a full-screen bar before the player selected a zoom level")
    -- A place without its own space around text takes the shared one.
    local padding = config.padding
    for _, value in ipairs({ 5, 15 }) do
        P.S.Set(ID, "padding", value)
        view:Refresh()
        local label = view.slots[1].label
        assert(select(4, label:GetPoint(label:GetNumPoints())) == -value, "the preview ignored the shared space around text")
    end
    P.S.Set(ID, "padding", padding)
    P.S.SetMany(ID, first)
end
mod.adapter.SetScope("bar2")
mw:RunTimers(200)
assert(P.S.SetMany(ID, { bar2Enabled = true, bar2Slot1 = P.Suite.DataTextSourceIndex.clock, bar2Vertical = false,
    bar2FullScreen = false }))
mw:RunTimers(200)

-- A write that changes the page's shape (an own style, the listed places) rebuilds the editor.
local function Spec(partKey)
    assert(mod.nav.SelectPart(partKey))
    mw:RunTimers(200)
    ui = mod.nav.ui
    return ui.dataTextGripSpec
end

-- The whole bar: Width / Height of bar 2, both axes, one write.
local spec = assert(Spec(nil), "the whole bar has no grips")
assert(spec.mode == "wh" and spec.axes == "xy", "the bar is not resized on both axes")
local w, h = spec.read()
assert(w == config.bar2Width and h == config.bar2Height, "the grips read another bar")
-- A stationary modifier change affects both the live sample and the one write on release.
do
    local env = F.env
    local cursor, pressed, modifier, write = env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown, P.SetMany
    local layer = env.CreateFrame("Frame", nil, env.UIParent)
    layer:SetSize(600, 300)
    local sample = env.CreateFrame("Frame", nil, layer)
    sample:SetSize(w, 36)
    sample:SetPoint("CENTER", layer, "CENTER")
    function sample:GetEffectiveScale() return 1 end
    config.bar2Height = 36
    local x, altReads = 100, 0
    local y, alt, down, saved, blocked
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return down end
    env.IsAltKeyDown = function()
        altReads = altReads + 1
        return alt
    end
    P.SetMany = function(id, values)
        assert(id == ID and not saved and not down and not blocked and values.bar2Height and not values.bar2Width)
        saved = values.bar2Height
        return true
    end
    local grips = P.PreviewResize.New({ layer = layer, spec = function() return spec end,
        combat = function() return blocked end })
    assert(grips:Attach(sample))
    local top
    for _, grip in ipairs(grips.grips) do if grip.point == "TOP" then top = grip end end
    assert(top and top:IsShown() and P.PreviewSnap.Enabled())
    local function Pull(route, startAlt, heldAlt, releaseAlt, last, expected, stop)
        y, alt, down, saved, blocked = 100, startAlt, true, nil, false
        top:GetScript("OnMouseDown")(top, "LeftButton")
        local update = assert(top:GetScript("OnUpdate"))
        y = 96
        update(top)
        assert(sample:GetHeight() == (startAlt and 28 or 26), "initial grip size")
        alt = heldAlt
        update(top)
        assert(sample:GetHeight() == (heldAlt and 28 or 26), "stationary Alt change missed")
        y, alt, down, blocked = 100 - last, releaseAlt, false, stop == "combat"
        if stop == "hide" then top:GetScript("OnHide")(top) else top:GetScript(route)(top, "LeftButton") end
        top:GetScript("OnMouseUp")(top, "LeftButton")
        assert(saved == expected, route .. " saved " .. tostring(saved) .. " instead of " .. tostring(expected))
        assert(not top:GetScript("OnUpdate") and sample:GetHeight() == 36)
    end
    for _, route in ipairs({ "OnMouseUp", "OnUpdate" }) do
        x, y, alt, down, saved, blocked, altReads = 100, 100, false, true, nil, false, 0
        top:GetScript("OnMouseDown")(top, "LeftButton")
        local update = assert(top:GetScript("OnUpdate"))
        x = 104
        update(top)
        alt = true
        update(top)
        assert(altReads == 0 and sample:GetHeight() == 36, "sideways movement polled Alt on the top grip")
        y = 96
        update(top)
        assert(altReads == 1 and sample:GetHeight() == 28)
        y = 99.9
        update(top)
        alt, down = false, false
        top:GetScript(route)(top, "LeftButton")
        assert(altReads == 1 and not saved, "rounded return to the initial height kept polling Alt")
        x = 100
        Pull(route, false, true, true, 4, 28)
        Pull(route, true, false, false, 4, 26)
        Pull(route, true, true, true, 6, 24)
        Pull(route, false, false, true, 4, 28)
        Pull(route, true, true, true, 0, nil)
        Pull(route, true, true, true, 6, nil, "combat")
        Pull(route, true, true, true, 6, nil, "hide")
        -- Even a snap back to the initial height must still respond to Alt.
        config.bar2Height = 26
        sample:SetHeight(26)
        y, alt, down, saved, blocked = 100, false, true, nil, false
        top:GetScript("OnMouseDown")(top, "LeftButton")
        y = 101
        update = assert(top:GetScript("OnUpdate"))
        update(top)
        assert(sample:GetHeight() == 26)
        alt = true
        update(top)
        assert(sample:GetHeight() == 28)
        down = false
        top:GetScript(route)(top, "LeftButton")
        assert(saved == 28)
        config.bar2Height = 36
        sample:SetHeight(36)
        for _, last in ipairs({ 0, 6 }) do
            y, alt, down, saved, blocked = 100, true, true, nil, false
            top:GetScript("OnMouseDown")(top, "LeftButton")
            y, down = 100 - last, false
            top:GetScript(route)(top, "LeftButton")
            assert(saved == (last == 6 and 24 or nil), "click or movement before the first update")
        end
    end
    grips:Hide()
    layer:Hide()
    config.bar2Height = h
    env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown, P.SetMany = cursor, pressed, modifier, write
end
local width, height = spec.clamp(503, 31, true, 0)
assert(width == 505 and height == 31, "the bar width did not snap to its step")
assert(spec.write(width, height) and config.bar2Width == 505 and config.bar2Height == 31, "the grips did not write bar 2")
assert(config.bar1Width ~= 505, "the grips wrote another bar")
-- Fit text draws a bar as long as its text needs: a drag starts at that length, ends there at the least, and the bar
-- then keeps the length the drag showed. A drag of the thickness alone leaves the saved length as it is. All through
-- the page's own grips.
do
    local env, source, before = F.env, P.Suite.DataTextSourceIndex, {}
    local values = { bar2Layout = P.Suite.DataTextLayout.FIT, bar2Width = 180, bar2Height = 28, bar2Vertical = false }
    for slot = 1, 12 do values["bar2Slot" .. slot] = slot <= 2 and source.durability or source.none end
    for key in pairs(values) do before[key] = config[key] end
    local cursor, pressed, modifier = env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown
    local x, y, down = 0, 0, false
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return down end
    env.IsAltKeyDown = function() return true end
    for _, vertical in ipairs({ false, true }) do
        local name = vertical and "a vertical bar: " or "a horizontal bar: "
        local function Size()
            local width, height = ui.preview.sample:GetSize()
            if vertical then return height, width end
            return width, height
        end
        -- Drags a corner so that the length and the thickness would change by that much; returns the size it showed.
        local function Drag(length, thickness)
            Spec(nil)
            local grip
            for _, one in ipairs(ui.dataTextGrips.grips) do
                if one:IsShown() and one.gx ~= .5 and one.gy ~= .5 then grip = one end
            end
            assert(grip, name .. "no corner grip")
            local scale = ui.preview.sample:GetEffectiveScale()
            local width, height = length, thickness
            if vertical then width, height = thickness, length end
            x, y, down = 500, 500, true
            grip:GetScript("OnMouseDown")(grip, "LeftButton")
            x, y = x + width * scale * (grip.gx - .5), y + height * scale * (grip.gy - .5)
            grip:GetScript("OnUpdate")(grip)
            local first, second = Size()
            down = false
            grip:GetScript("OnMouseUp")(grip, "LeftButton")
            mw:RunTimers(200)
            return first, second
        end
        values.bar2Vertical = vertical
        assert(P.S.SetMany(ID, values))
        mw:RunTimers(200)
        Spec(nil)
        local text = Size()
        assert(text > 200 and text < 850, "the sample text is " .. text .. " long")
        assert((select(2, Drag(0, 12))) > 28 and config.bar2Height > 28, name .. "the thickness did not follow its grip")
        assert(config.bar2Width == 180 and Size() == text, name .. "a drag of the thickness saved the length " .. config.bar2Width)
        for _, length in ipairs({ 45, -300 }) do
            local shown = Drag(length, 0)
            assert(Size() == shown and config.bar2Width == shown,
                ("%sshowed %s, went to %s and saved %s"):format(name, shown, Size(), config.bar2Width))
        end
        assert(config.bar2Width >= text and config.bar2Width < text + 5, name .. "a drag below the text saved " .. config.bar2Width)
    end
    env.GetCursorPosition, env.IsMouseButtonDown, env.IsAltKeyDown = cursor, pressed, modifier
    assert(P.S.SetMany(ID, before))
    mw:RunTimers(200)
    spec = Spec(nil)
end
-- A full-screen bar keeps its length; a vertical bar draws the length upright.
assert(P.S.Set(ID, "bar2FullScreen", true))
assert(Spec(nil).axes == "y", "a full-screen bar offered its length")
assert(P.S.SetMany(ID, { bar2FullScreen = false, bar2Vertical = true }))
spec = Spec(nil)
spec.write(40, 300)
assert(config.bar2Height == 40 and config.bar2Width == 300, "a vertical bar did not swap its axes")
assert(P.S.Set(ID, "bar2Vertical", false))

-- No grips for a bar's own size on All bars (its tab edits them).
mod.adapter.SetScope("allBars")
mw:RunTimers(200)
assert(Spec(nil) == nil, "All bars offered grips for one bar's size")
mod.adapter.SetScope("bar2")
mw:RunTimers(200)

-- A place: its scale from a corner, in percent; its width share (Fixed width) from the edges.
assert(P.S.Set(ID, "bar2Layout", P.Suite.DataTextLayout.EQUAL))
spec = assert(Spec("place1"), "the selected place has no grips")
assert(spec.mode == "uniform" and spec.live == "scale")
assert(spec.write((spec.clamp(151, nil, true, 0))) and config.bar2Slot1Scale == 150, "the place scale was not written")
spec = assert(Spec("place1").edges, "the place has no width grips in Fixed width")
assert(spec.mode == "wh" and spec.axes == "x")
config.bar2Slot1Weight = 100
spec.read()
spec.clamp(80, 20, true, 0)
local a = spec.clamp(122, 20, true, 0)
assert(spec.write(a, 20) and config.bar2Slot1Weight == 155, "the width share did not follow the drawn width: "
    .. tostring(config.bar2Slot1Weight))
assert(P.S.Set(ID, "bar2Layout", P.Suite.DataTextLayout.FIT))
assert(Spec("place1").edges == nil, "a Fit text bar offered width grips")

-- Text: its size from a corner of the first place; the shared key on All bars, the own key on an
-- own-style bar.
mod.adapter.SetScope("allBars")
mw:RunTimers(200)
spec = assert(Spec("text"), "the text has no size grip on All bars")
assert(spec.write((spec.clamp(15, nil, true, 0))) and config.fontSize == 15, "the shared text size was not written")
assert(P.S.SetMany(ID, { bar2StyleOverride = true }))
mw:RunTimers(1000)
mod.adapter.SetScope("bar2")
mw:RunTimers(200)
spec = assert(Spec("text"), "an own-style bar has no text size grip")
do
    local function Header()
        mw:RunTimers(300)
        local preview = mod.nav.ui.preview
        local info = assert(preview.scopeInfo, "missing scope beside the actual sample")
        assert(info:IsVisible() and preview.viewTop > preview.options.scopeHeight)
        return info
    end
    local function Jump()
        local button = Header().jump
        assert(button:IsVisible() and button:IsEnabled())
        button:GetScript("OnClick")(button, "LeftButton")
        return Header()
    end
    local one, two = P.DataTextPage.BarName(1), P.DataTextPage.BarName(2)
    local own = Header()
    assert(own.heading:find(two, 1, true) and own.detail:GetText() == P.Tr("Own style") and own.target == "allBars")
    local shared = Jump()
    assert(mod.scope == "allBars" and shared.target == "bar1" and shared.detail:GetText():find(one, 1, true))
    assert(shared.heading == P.Tr("Shared style (%d/%d bars)"):format(1, 2))
    assert(shared.names:find(P.Tr("Own style") .. " - " .. two, 1, true))
    assert(mod.nav.SelectPart("dataOptions"))
    assert(Header().heading:find(P.Tr("Global"), 1, true), "global source options incorrectly marked as shared styling")
    assert(mod.nav.SelectPart("text"))
    assert(Jump().detail:GetText() == P.Tr("Uses the shared style") and mod.scope == "bar1")
    assert(not config.bar1StyleOverride and config.bar2StyleOverride and config.fontSize == 15)
    assert(P.S.SetMany(ID, { bar1StyleOverride = true }))
    mw:RunTimers(1000)
    mod.adapter.SetScope("allBars")
    assert(mod.nav.SelectPart("text"))
    local none = Header()
    assert(none.heading == P.Tr("Shared style (%d/%d bars)"):format(0, 2))
    assert(not none.jump:IsShown() and mod.nav.ui.preview.note:IsVisible(), "left a stale sample button while no bar inherits")
    assert(P.S.SetMany(ID, { bar1StyleOverride = false }))
    mw:RunTimers(1000)
    mod.adapter.SetScope("bar2")
    spec = assert(Spec("text"))
end
assert(spec.write((spec.clamp(17, nil, true, 0))) and config.bar2FontSize == 17 and config.fontSize == 15,
    "an own-style bar's text size wrote the shared key")
assert(P.S.SetMany(ID, { bar2StyleOverride = false }))
mw:RunTimers(1000)
-- A bar following All bars still has its own text inspector. A size edit
-- through its actual corner grip must not resize the other bars.
mod.adapter.SetScope("bar2")
spec = assert(Spec("text"), "a linked bar lost its text inspector")
assert(spec.read() == 15 and ui.dataTextFields:BoxFor("bar2FontSize"), "the field used a dormant size")
assert(spec.write(16) and config.bar2StyleOverride and config.bar2FontSize == 16 and config.fontSize == 15)
assert(config.bar2BackgroundOpacity == config.backgroundOpacity and not config.bar1StyleOverride)
assert(P.S.SetMany(ID, { bar2StyleOverride = false }))
mw:RunTimers(1000)

-- The exact values: the selection bar's fields of the selected part (none in the inspector).
mod.adapter.SetScope("bar2")
mw:RunTimers(200)
Spec(nil)
local fields = assert(ui.dataTextFields, "the whole bar has no exact fields")
for _, key in ipairs({ "bar2Width", "bar2Height", "bar2X", "bar2Y", "bar2MinimapDockGap" }) do
    assert(fields:BoxFor(key), key .. " has no exact field")
end
assert(not fields:BoxFor("bar2Layer"), "the layer shortcut has a duplicate numeric field")
assert(P.S.SetMany(ID, { bar2Layer = 7 }))
assert(ui.preview.footer and ui.preview.footer > 0, "the canvas left no room for the fields")
Spec("place1")
for _, key in ipairs({ "bar2Width", "bar2X", "bar2Y" }) do assert(fields:BoxFor(key), key) end
assert(fields:BoxFor("bar2Slot1Scale"), "a place has no exact scale field")

-- The Layer chip's popup (EditorChips calls adapter.OpenLayer): one step forward is one write.
local opened
local menu, hostLayers = P.AnchoredContextMenu, P.HM.ShowLayers
P.HM.ShowLayers = nil -- exercise the Suite layer menu on hosts without a layer overview
P.AnchoredContextMenu = function(_, build)
    local entries = {}
    local fake = { CreateTitle = function() end, CreateDivider = function() end,
        CreateRadio = function() return {} end,
        CreateButton = function(_, text, click)
            entries[text] = click
            return { SetEnabled = function() end, SetTooltip = function() end }
        end }
    build(nil, fake)
    opened = entries
end
assert(mod.adapter.OpenLayer(ui, ui.inspector) ~= false and opened, "the Layer chip did not open the layer popup")
opened[P.Tr("Bring forward")]()
assert(config.bar2Layer == 8, "Bring forward did not raise the layer")
P.AnchoredContextMenu, P.HM.ShowLayers = menu, hostLayers

-- No geometry key has a slider: the registry rows are preview-edited or number fields.
local registry = mod.registry
for _, key in ipairs({ "bar2Width", "bar2Height", "bar2X", "bar2Y", "bar2Slot1Scale", "bagBadgeSize", "fontSize",
    "bar2Layer", "bar2MinimapDockGap", "bar2Slot1Weight" }) do
    local record = registry.Setting(key)
    assert(record and registry.PreviewEdited(record), key .. " is not edited in the preview")
    assert(registry.RowId(record, key) == nil, key .. " would get a row in the inspector")
end
-- Sizes without a frame of their own (line thickness, a broker's width cap) stay number fields.
for _, key in ipairs({ "borderSize", "separatorSize", "bar2Slot1MaxWidth" }) do
    assert(registry.Setting(key).number, key .. " is not a number field")
end
-- Preview dividers anchor on the leading pixel edge ("LEFT" / "TOP"), matching live bars.
do
    local prev = {
        separatorEnabled = config.separatorEnabled, separatorSize = config.separatorSize,
        bar2Slot2 = config.bar2Slot2, bar2Vertical = config.bar2Vertical,
    }
    assert(P.S.SetMany(ID, { separatorEnabled = true, separatorSize = 1,
        bar2Slot2 = P.Suite.DataTextSourceIndex.fps, bar2Vertical = false }))
    mw:RunTimers(200)
    local preview = mod.nav.ui.preview
    preview:Refresh()
    local d = assert(preview.slots[1] and preview.slots[1].divider, "missing preview divider")
    local pt, _, relPt = d:GetPoint(1)
    assert(d:IsShown() and pt == "LEFT" and relPt == "LEFT",
        "horizontal preview divider must anchor LEFT/LEFT, got " .. tostring(pt) .. "/" .. tostring(relPt))
    assert(P.S.Set(ID, "bar2Vertical", true))
    mw:RunTimers(200)
    preview:Refresh()
    pt, _, relPt = d:GetPoint(1)
    assert(d:IsShown() and pt == "TOP" and relPt == "TOP",
        "vertical preview divider must anchor TOP/TOP, got " .. tostring(pt) .. "/" .. tostring(relPt))
    assert(P.S.SetMany(ID, prev))
    mw:RunTimers(200)
end
-- Nothing runs while idle: the grips have no OnUpdate after a write.
for _, grip in ipairs(ui.dataTextGrips.grips or {}) do
    assert(not grip:GetScript("OnUpdate"), "a resize grip kept an OnUpdate while idle")
end
-- The real bar inspector names the outline barNTextOutline, but its
-- rendering is barNFontRendering. Only the compatibility popup is intercepted.
do
    local key, open = "bar2TextOutline", M.Widgets.OpenDropdown
    for _, own in ipairs({ false, true }) do
        local shared, localMode = own and 1 or 3, own and 3 or 1
        local initial = own and 1 or 3
        assert(P.SetMany(ID, { enabled = true, fontRendering = shared, textOutline = 1, fontSize = 17,
            bar1StyleOverride = false, bar1FontRendering = 1, bar1TextOutline = 3,
            bar2Enabled = true, bar2StyleOverride = own, bar2FontRendering = localMode,
            bar2TextOutline = initial, bar2FontSize = 12 }))
        mw:RunTimers(1000)
        mod.adapter.SetScope("bar2")
        assert(mod.nav.Reveal(key), "bar 2 outline is unreachable")
        mw:RunTimers(1000)
        local entry = assert(mod.allSettings.Reveal(mod.nav.ui, key, { quiet = true }))
        local widget = assert(entry.widgets[1])
        local choose
        M.Widgets.OpenDropdown = function(anchor, options, _, pick)
            assert(anchor == widget and #options == 2 and options[1].value == "SMOOTH" and options[2].value == "SHARP")
            choose = pick
        end
        local steps, revision = #M.historyUndo, P.dataRevision
        widget._msuf2OnValueChanged(2) -- Thick outline
        mw:RunTimers(1000)
        M.Widgets.OpenDropdown = open
        assert(choose and #M.historyUndo == steps and revision == P.dataRevision
            and config.bar2StyleOverride == own and config.bar2FontRendering == localMode and config.bar2TextOutline == initial,
            "bar 2 wrote Thick outline before a compatible rendering was chosen")
        choose(own and "SMOOTH" or "SHARP")
        mw:RunTimers(1000)
        assert(config.bar2StyleOverride and config.bar2FontRendering == (own and 1 or 2) and config.bar2TextOutline == 2
            and config.bar2FontSize == (own and 12 or 17) and #M.historyUndo == steps + 1,
            "bar 2 did not apply rendering and Thick outline in one edit")
        assert(config.fontRendering == shared and config.textOutline == 1 and not config.bar1StyleOverride
            and config.bar1FontRendering == 1 and config.bar1TextOutline == 3, "bar 2 changed another text style")
    end
end
print("DataTexts preview geometry PASS")
