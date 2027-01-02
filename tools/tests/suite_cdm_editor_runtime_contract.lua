local root = assert(arg[1])
local originalLoad, runtime = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_CooldownManager/Bootstrap.lua", 1, true) then runtime = namespace end
        return chunk(addon, namespace)
    end
end
assert(originalLoad(root .. "/tools/tests/suite_cooldown_manager_contract.lua"))()
loadfile = originalLoad
local C, NS, S = runtime.CDM, runtime.NS, runtime.Suite
local CDM = NS.CDM
local config = S.Config("cooldownManager")
config.listsData = assert(CDM.Codec.EncodeLists({ specs={ [266]={ess={"s133","s1459"},bar={"a1459"}} },
    replace={ [266]={ess=true,bar=true} } }))
config.spellsData = assert(CDM.Codec.EncodeSpells({ e={s133={icon=101}},s={ [266]={s133={icon=12345}} } }))
C.Cold()
local player, liveLists, liveSpells, plans = C.state.specID, C.lists, C.spells, C.plans
local context = S.CooldownManagerEditorContext(266,9)
assert(context.spec == 266 and context.bars.ess[1].key == "s133" and context.bars.ess[2].key == "s1459",
    "foreign runtime view lost exact saved order")
assert(context.bars.bar[1].key == "a1459" and context.bars.bar[1].family == 2,
    "foreign aura list changed family")
assert(context.choices.s133.icon == 12345, "foreign preview inherited the player's overrides")
local stage = CreateFrame("Frame")
local canvas = assert(S.CooldownManagerRenderPreview(stage,"ess",600,200,context))
assert(canvas.keys[1] == "s133" and canvas.textures[1] == 12345 and canvas.fakes[1].ov.icon == 12345,
    "foreign canvas is a readonly class example or paints the wrong override")
assert(C.state.specID == player and C.lists == liveLists and C.spells == liveSpells and C.plans == plans,
    "foreign preview mutated live CDM state")
do
    local tile, saved = canvas.icons[1], context.choices.s133
    local before = tile.lastSwipe
    for _, mode in ipairs({ 3, 2 }) do
        local trial = { slot = "ess", key = "s133", fields = { swipe = mode } }
        S.CooldownManagerRenderPreview(stage, "ess", 600, 200, context, "spellPreview", trial)
        assert(tile.lastSwipe == mode and context.choices.s133 == saved and saved.swipe == nil, "spell swipe trial failed")
    end
    S.CooldownManagerRenderPreview(stage, "ess", 600, 200, context)
    assert(tile.lastSwipe == before and canvas.fakes[1].ov == saved, "spell preview was not restored")
end
local warm = S.CooldownManagerEditorContext(266,9)
assert(warm == context and warm.bars.ess == context.bars.ess, "unchanged foreign context allocated new rows")
S.CooldownManagerRenderPreview(stage,"ess",600,200)
canvas = assert(S.CooldownManagerRenderPreview(stage,"ess",600,200,context))
assert(canvas.keys[1] == "s133" and canvas.textures[1] == 12345 and canvas.count == 2,
    "returning to the same foreign spec retained the player's cached content")
config.spellsData = assert(CDM.Codec.EncodeSpells({ s={ [266]={s133={icon=54321}} } }))
local updated = S.CooldownManagerEditorContext(266,9)
assert(updated ~= context and updated.choices.s133.icon == 54321, "foreign override cache stayed stale")
assert(S.CooldownManagerRenderPreview(stage,"ess",600,200,updated).textures[1] == 54321,
    "foreign canvas ignored a saved override edit")
do
    local saved, lists, spells = config.variantLists, config.listsData, config.spellsData
    local second = CDM.GroupSpec(266, 2)
    local function Fill(spec)
        config.variantLists = assert(CDM.Codec.EncodeLists({ specs = { [spec] = { ess = { "s1459" } } } }))
    end
    Fill(266)
    local filled = S.CooldownManagerEditorContext(266, 9)
    assert(#filled.bars.ess == 1 and filled.bars.ess[1].key == "s1459" and filled.lists.replace[266].ess,
        "foreign editor ignored the variant's replacement list")
    assert(filled.records.s1459.slot == "ess" and filled.bars.bar[1].key == "a1459",
        "foreign variant lost a picker home or changed an unrelated bar")
    local preview = S.CooldownManagerRenderPreview(stage, "ess", 600, 200, filled)
    assert(preview.n == 1 and preview.keys[1] == "s1459", "foreign preview retained base rows")
    assert(S.CooldownManagerEditorContext(266, 9) == filled, "unchanged variant rebuilt the editor context")
    local seeded = S.CooldownManagerEditorContext(second, 9)
    assert(#seeded.bars.ess == 2 and seeded.bars.ess[1].key == "s133", "secondary inherited a primary-only variant")
    Fill(second)
    local secondary = S.CooldownManagerEditorContext(second, 9)
    assert(#secondary.bars.ess == 1 and secondary.bars.ess[1].key == "s1459"
        and secondary.bars.bar[1].key == "a1459" and secondary.choices.s133.icon == 54321,
        "secondary variant displaced the initial copy of other bars or spell overrides")
    assert(#S.CooldownManagerEditorContext(266, 9).bars.ess == 2, "secondary variant affected the primary")
    Fill(266)
    assert(#S.CooldownManagerEditorContext(266, 9).bars.ess == 1, "variant switch retained base rows")
    config.variantLists = saved
    local restored = S.CooldownManagerEditorContext(266, 9)
    assert(#restored.bars.ess == 2 and restored.bars.ess[1].key == "s133", "removing a variant left stale editor rows")
    assert(config.listsData == lists and config.spellsData == spells, "foreign preview wrote effective data to the profile")
end
local color = S.ClassRGB
S.ClassRGB = function(token) assert(token == "WARLOCK"); return .4, .2, .8 end
config[CDM.KEYS.ess.borderClass] = true
C.Cold()
local colored = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
canvas = S.CooldownManagerRenderPreview(stage, "ess", 600, 200, colored)
local view = canvas.icons[1].styleView
assert(view ~= C.views.ess and not view.borderClass and view.borderR == .4 and view.borderG == .2 and view.borderB == .8
    and C.views.ess.borderClass, "foreign class coloring used or mutated the player's live view")
assert(S.CooldownManagerRenderPreview(stage, "ess", 600, 200, colored).icons[1].styleView == view,
    "warm foreign class paint allocated another view")
local styles, style = 0, C.Icons.StyleIcon
C.Icons.StyleIcon = function(...) styles = styles + 1; return style(...) end
S.ClassRGB = function() return .8, .2, .4 end
S.CooldownManagerRenderPreview(stage, "ess", 600, 200, colored)
assert(styles == canvas.count and view.borderR == .8, "changed class palette did not restyle the foreign preview")
C.Icons.StyleIcon, S.ClassRGB = style, color
-- A skinned bar's editor preview: the border-0 view of the skinned icon
-- style is built from the editor's own view (selected-class colors, its own
-- style generation), so a warm render restyles nothing.
do
    local HB = NS.HostBridge
    local look, paint = HB.IconSkinLook, HB.PaintIconSkin
    local LOOK = { signature = "K:EDITOR", skin = {} }
    HB.IconSkinLook = function(choice) if choice == "DEFAULT" or choice == "FRAME_BEVEL" then return LOOK end end
    HB.PaintIconSkin = function(_, skin) return skin ~= nil end
    S.ClassRGB = function(token) if token == "WARLOCK" then return .4, .2, .8 end return .9, .9, .9 end
    local keys = CDM.KEYS.ess
    local saved = { config[keys.iconSkin], config[keys.cooldownDuration], config[keys.barClass], config[keys.showIconBorder] }
    config[keys.iconSkin], config[keys.cooldownDuration], config[keys.barClass], config[keys.showIconBorder] = "DEFAULT", true, true, true
    C.Cold()
    local skinned = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    local painted = S.CooldownManagerRenderPreview(stage, "ess", 600, 200, skinned)
    local icon = painted.icons[1]
    local editorView = icon.styleView
    assert(editorView ~= C.views.ess and editorView.decor and editorView.decor.skin == LOOK and icon.border == 0,
        "a skinned bar's foreign preview draws the skin")
    assert(icon.timerBar and icon.timerBar.r == .4 and icon.timerBar.g == .2 and icon.timerBar.b == .8,
        "the skinned foreign preview must use the selected class's colors")
    assert(icon.styleGen == editorView.styleGen, "the skinned foreign preview keeps the editor view's style generation")
    local restyles, inner = 0, C.Icons.StyleIcon
    C.Icons.StyleIcon = function(...) restyles = restyles + 1; return inner(...) end
    S.CooldownManagerRenderPreview(stage, "ess", 600, 200, skinned)
    C.Icons.StyleIcon = inner
    assert(restyles == 0, "a warm skinned foreign preview restyled " .. restyles .. " icons")
    -- A skin replaces the cooldown row's border only while the icon is visible.
    local widget = getmetatable(stage)
    function widget:SetOrientation(value) self.orientation = value end
    function widget:SetReverseFill(value) self.reversed = value end
    local previous = { config[keys.barWidth], config[keys.barHeight], config[keys.border], config[keys.barIcon], config[keys.fillAxis] }
    config[keys.border] = 4
    local function CheckTimer(axis, width, height, look, show, length, thickness)
        config[keys.fillAxis], config[keys.barWidth], config[keys.barHeight] = axis, width, height
        config[keys.iconSkin], config[keys.barIcon] = look, show
        C.Settings.ReadViews(config)
        if width == 0 then C.Settings.MatchWidth("ess", 10) end
        local live = C.views.ess
        local w, h = C.Grid.Cells(live, 1)
        if axis > 2 then w, h = h, w end
        assert(w == length and h == thickness, ("timer grid %s %dx%d, expected %dx%d"):format(look, w, h, length, thickness))
        local holder = S.CooldownManagerRenderPreview(stage, "ess", 1000, 400, skinned)
        local item = holder.items[1]
        local cw, ch = C.Layout.Metrics(live)
        assert(item:GetWidth() == cw and item:GetHeight() == ch, "skinned hit region differs from live cell")
        assert((axis > 2 and holder.pvH or holder.pvW) == (axis > 2 and ch or cw))
        assert(item.timerBar.innerWidth > 0 and item.timerBar.innerHeight > 0 and config[keys.barWidth] == width)
    end
    for axis = 1, 4 do
        CheckTimer(axis, 180, 40, "FRAME_BEVEL", true, 180, 40)
        CheckTimer(axis, 10, 40, "CUSTOM", true, 51, 40)
        CheckTimer(axis, 10, 40, "FRAME_BEVEL", true, 43, 40)
        CheckTimer(axis, 10, 8, "FRAME_BEVEL", true, 11, 8)
        CheckTimer(axis, 10, 8, "FRAME_BEVEL", false, 10, 9)
        CheckTimer(axis, 180, 8, "FRAME_BEVEL", true, 180, 8)
        CheckTimer(axis, 180, 8, "CUSTOM", true, 180, 9)
        CheckTimer(axis, 0, 40, "FRAME_BEVEL", true, 43, 40)
        config[keys.showIconBorder] = false
        CheckTimer(axis, 10, 8, "FRAME_BEVEL", true, 11, 8)
        assert(not C.views.ess.skin)
        config[keys.showIconBorder] = true
    end
    config[keys.barWidth], config[keys.barHeight], config[keys.border], config[keys.barIcon], config[keys.fillAxis] = unpack(previous, 1, 5)
    config[keys.iconSkin], config[keys.cooldownDuration], config[keys.barClass], config[keys.showIconBorder] = saved[1], saved[2], saved[3], saved[4]
    HB.IconSkinLook, HB.PaintIconSkin, S.ClassRGB = look, paint, color
    C.Cold()
end
-- A timer texture fits its edge to the row before reserving room for the icon and fill.
do
    local bridge, noop = NS.HostBridge, function() end
    local old = bridge.BorderStyles
    local styles = {
        Resolve = function(key) return key end,
        Placement = function(key) return key == "SHADOW" and "inner" or "outer" end,
        EdgeSize = function(key, n) return (key == "GLOW" and 3 or 4) * n end,
        Create = function() return {} end, SetTexture = noop, Apply = noop, Hide = noop,
    }
    bridge.BorderStyles = function() return styles end
    local fit, fits = NS.ShapeArt.FitBorder, 0
    NS.ShapeArt.FitBorder = function(...)
        fits = fits + 1
        return fit(...)
    end
    local function CheckFit(border, width, height, unit, expected, calls)
        local row = { kind = C.Const.KIND.COOLDOWN, cooldownDuration = true, barIcon = true,
            barWidth = width, barHeight = height, borderArt = NS.ShapeArt.BorderLook("GLOW", border) }
        fits = 0
        local w, h = C.Grid.Cells(row, unit)
        assert(w == expected and h == math.floor(height / unit + .5) and fits == calls,
            ("GLOW %d at %dx%d returned %dx%d (grid fits = %d)"):format(border, width, height, w, h, fits))
    end
    CheckFit(3, 16, 8, 1, 16, 0)
    CheckFit(3, 14, 8, 1, 14, 0)
    CheckFit(1, 8, 8, 1, 11, 0)
    CheckFit(1, 11, 8, 1, 11, 0)
    CheckFit(1, 13, 8, 1, 13, 0)
    CheckFit(1, 14, 8, .82, 18, 1)
    -- Just below a gap rounding boundary the fitted edge can reach two pixels.
    CheckFit(3, 14, 9, 1 - 2^-53, 15, 1)
    NS.ShapeArt.FitBorder = fit
    for _, slot in ipairs({ "ess", "bar" }) do
        local k, restore = CDM.KEYS[slot], {}
        for _, key in pairs(k) do restore[key] = config[key] end
        if slot == "ess" then config[k.cooldownDuration], config[k.iconSkin] = true, "CUSTOM" end
        config[k.showIconBorder], config[k.border], config[k.barHeight] = true, 4, 8
        local function Check(axis, texture, width, show, expected)
            config[k.fillAxis], config[k.borderTexture], config[k.barWidth], config[k.barIcon] = axis, texture, width, show
            C.Settings.ReadViews(config)
            if width == 0 then C.Settings.MatchWidth(slot, 16) end
            local view = C.views[slot]
            local length, height = C.Grid.Cells(view, 1)
            if axis > 2 then length, height = height, length end
            assert(length == expected and height == 8, ("%s %s timer %dx%d"):format(slot, texture, length, height))
            local w, h = C.Layout.Metrics(view)
            local drawn = S.CooldownManagerRenderPreview(stage, slot, 1000, 400, context)
            local item = drawn.items[1]
            assert(item:GetWidth() == w and item:GetHeight() == h and config[k.barWidth] == width)
            local px = C.Const.Px()
            local _, inset = NS.ShapeArt.FitBorder(assert(view.borderArt), w, h, px)
            local side = (axis > 2 and w or h) - 2 * inset * px
            assert(math.abs((item.icon or item.tex):GetWidth() - side) < .001 and side >= px)
            if slot == "ess" then
                assert(math.min(item.timerBar.innerWidth, item.timerBar.innerHeight) >= px - .001)
            end
        end
        for axis = 1, 4 do
            Check(axis, "SHADOW", 180, true, 180)
            Check(axis, "GLOW", 180, true, 180)
            Check(axis, "GLOW", 16, true, 16)
            Check(axis, "BLIZZARD", 16, true, 16)
            Check(axis, "GLOW", 0, true, 16)
            Check(axis, "GLOW", 8, true, slot == "ess" and 11 or 9)
            Check(axis, "GLOW", 8, false, 8)
            Check(axis, "SHADOW", 180, true, 180)
        end
        config[k.fillAxis], config[k.borderTexture], config[k.border], config[k.barWidth] = 1, "GLOW", 1, 14
        C.Settings.ReadViews(config)
        local view = C.views[slot]
        local w, h = C.Grid.Cells(view, .82)
        -- At 17 pixels, two 2px insets and the 2 UI unit gap leave only .56px on cooldown timers.
        assert(w == (slot == "ess" and 18 or 17) and h == 10, "fractional timer fill")
        config[k.barWidth], config[k.barHeight] = 3, 40
        C.Settings.ReadViews(config)
        assert(C.Grid.Cells(view, 1) == (slot == "ess" and 43 or 41), "short timer fitted on wrong axis")
        for key, value in pairs(restore) do config[key] = value end
        C.Settings.ReadViews(config)
        S.CooldownManagerRenderPreview(stage, slot, 1000, 400, context)
    end
    bridge.BorderStyles = old
    C.Cold()
end
-- The preview copy of another spec follows a live view that drops a field:
-- a matched bar width, a bar shape.
do
    local keys, follow = CDM.KEYS.bar, NS.ShapeArt.Follow
    local saved = { config[keys.barWidth], config[keys.fillAxis] }
    local ctx = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    local material
    NS.ShapeArt.Follow = function() return nil, material end
    local function Copy(width)
        config[keys.barWidth] = width
        C.Cold()
        assert(S.CooldownManagerEditorContext(266, 9, "WARLOCK") == ctx, "a bar width rebuilt the editor context")
        local live = C.views.bar
        local copy = C.Editor.View(ctx, "bar", live)
        for field in pairs(copy) do
            assert(live[field] ~= nil or field:find("^editor"), "the preview of another spec keeps the dropped " .. field)
        end
        assert(copy.barW == live.barW and copy.matchW == live.matchW and copy.barMaterial == material)
    end
    -- Sizes land on whole pixels.
    local function Drawn(axis, length)
        local drawn = S.CooldownManagerRenderPreview(stage, "bar", 1000, 400, ctx)
        return math.abs((axis > 2 and drawn.pvH or drawn.pvW) - length) < 1
    end
    for _, axis in ipairs({ 1, 3 }) do
        config[keys.fillAxis] = axis
        Copy(0)
        C.Settings.MatchWidth("bar", 62)
        assert(Drawn(axis, 62), "the preview of another spec missed the matched width")
        Copy(300)
        assert(Drawn(axis, 300), "a fixed bar width kept the matched size")
        Copy(0)
        assert(Drawn(axis, assert(C.views.bar.barW)), "a bar back at width 0 does not match again")
    end
    -- The preview holder, hit region and fill must agree even below the icon size.
    for _, slot in ipairs({ "bar", "ess" }) do
        local k, restore = CDM.KEYS[slot], {}
        local function Set(key, value)
            if restore[key] == nil then restore[key] = config[key] end
            config[key] = value
        end
        if slot == "ess" then Set(k.cooldownDuration, true) end
        Set(k.barWidth, 10)
        Set(k.barHeight, 40)
        Set(k.border, 2)
        for axis = 1, 4 do
            Set(k.fillAxis, axis)
            for _, side in ipairs({ 1, 2, 0 }) do
                Set(k.barIcon, side ~= 0)
                Set(k.barIconSide, math.max(1, side))
                C.Cold()
                local drawn = S.CooldownManagerRenderPreview(stage, slot, 1000, 400, ctx)
                local item = assert(drawn.items[1])
                local icon = item.icon or item.tex
                local length = axis > 2 and item:GetHeight() or item:GetWidth()
                assert(length == (axis > 2 and drawn.pvH or drawn.pvW))
                assert(config[k.barWidth] == 10 and icon:IsShown() == (side ~= 0))
                if side == 0 then
                    assert(math.abs(length - 10) < 1)
                else
                    assert(length > icon:GetWidth() and icon:GetWidth() == icon:GetHeight(), "timer icon exceeds " .. slot)
                    if slot == "ess" then
                        assert(item.timerBar.innerWidth > 0 and item.timerBar.innerHeight > 0)
                    end
                end
            end
        end
        local view = C.views[slot]
        local gen = view.layoutGen
        Set(k.barIcon, true)
        C.Settings.ReadViews(config)
        assert(view.layoutGen > gen and view.barWidth == 10)
        Set(k.barWidth, 0)
        C.Settings.ReadViews(config)
        C.Settings.MatchWidth(slot, 10)
        local _, length = C.Layout.Metrics(view)
        assert(length > 40 and view.barW == 10 and view.barWidth == 0)
        C.Settings.MatchWidth(slot, 90)
        gen = view.layoutGen
        C.Settings.ReadViews(config)
        assert(view.layoutGen == gen and math.abs(select(2, C.Layout.Metrics(view)) - 90) < 1)
        Set(k.barWidth, 10)
        C.Settings.ReadViews(config)
        assert(view.layoutGen > gen and not view.barW and not view.matchW)
        for key, value in pairs(restore) do config[key] = value end
    end
    material = "DEFAULT"
    Copy(300)
    material = nil
    Copy(300)
    NS.ShapeArt.Follow, config[keys.barWidth], config[keys.fillAxis] = follow, saved[1], saved[2]
    C.Cold()
end
-- Hover borrows the exact canvas sample, even in a different spec or with
-- normal glows off. It must not replace its choices or its held timer.
do
    local focus = assert(S.CooldownManagerPreviewGlow, "missing glow preview")
    local saved, spells = config.spellsData, C.spells
    local widget = getmetatable(stage)
    function widget:SetClipsChildren(on) self.clip = on end
    function widget:SetBlendMode(mode) self.blend = mode end
    local ctx = S.CooldownManagerEditorContext(266, 9)
    ctx.choices.s133 = { glowStyle = 4, glowColor = "00ff00", procGlow = true, readyGlow = false }
    local function Draw(slot)
        return S.CooldownManagerRenderPreview(stage, slot or "ess", 600, 200, ctx)
    end
    local holder = Draw()
    local icon, other, ov = holder.icons[1], holder.icons[2], holder.fakes[1].ov
    S.CooldownManagerPreviewState(stage, "cooldown")
    assert(icon.simCooling and not icon.gStyle, "sample setup")
    local before = other.gStyle
    for i = 1, 6 do
        focus(stage, "ess", "s133", i)
        assert(icon.gStyle == i and icon.glow.shown and icon.gG == 1 and icon.gR == 0, "wrong style or tint " .. i)
        assert(other.gStyle == before and holder.fakes[1].ov == ov and ov.glowStyle == 4, "hover escaped the icon")
        Draw()
        S.CooldownManagerPreviewState(stage, "cooldown")
        assert(icon.simCooling and icon.cd.running and icon.gStyle == i, "hover lost on repaint")
    end
    focus(stage, "ess", "s133", 0)
    assert(icon.gStyle == C.views.ess.glowStyle, "the inherited row must preview the actual fallback")
    focus(stage)
    assert(not icon.gStyle and not icon.glow.shown and icon.simCooling and icon.cd.running, "hover changed the held state")
    S.CooldownManagerPreviewState(stage, "alert")
    assert(icon.gProc and icon.gStyle == 4)
    focus(stage, "ess", "s133", 3)
    assert(icon.gStyle == 3 and icon.glow.pulse.playing)
    focus(stage)
    assert(icon.gProc and icon.gStyle == 4 and not icon.glow.pulse.playing, "the previous glow must resume")
    focus(stage, "ess", "s133", 2)
    local rows = Draw("bar")
    assert(not icon.gStyle, "a recycled sample kept the hover")
    focus(stage, "bar", "a1459", 5)
    assert(rows.rows[1].gStyle == 5, "a timer row must show the sample too")
    -- Animated buff layouts normally omit inactive icons. Preview the
    -- focused one only, and restore the compact layout on leave or combat.
    local view = C.views.buf
    view.keepSlots, view.showMissing, view.centerFirst = false, false, false
    ctx.bars.buf = { { key = "a1459", texture = 1002, name = "Arcane Intellect" } }
    C.Preview.sim = true
    local buffs = Draw("buf")
    local buff = buffs.icons[1]
    assert(not rows.rows[1].gStyle and buffs.reflowing and not buff.layShown)
    focus(stage, "buf", "a1459", 6)
    assert(buff.gStyle == 6 and buff.layShown and not buff.simActive)
    Draw("buf")
    assert(buff.gStyle == 6 and buff.layShown, "a repaint hid the inactive sample")
    focus(stage)
    assert(not buff.gStyle and not buff.layShown and not buff.glow.lines[1].group.playing)
    focus(stage, "buf", "a1459", 2)
    C.state.inCombat = true
    C.Preview.HideLabels()
    focus(stage, "buf", "a1459", 1)
    assert(not buff.gStyle and not buff.layShown, "combat must clear and refuse new samples")
    C.state.inCombat, C.Preview.sim = false, false
    focus(stage, "buf", "a1459", 4)
    S.CooldownManagerReleasePreview(stage)
    assert(not buff.gStyle and config.spellsData == saved and C.spells == spells, "release failed")
end
do
    local profile = NS.Database.GetActiveProfileName()
    NS.RootDB.cdmEditorCatalog = { [profile] = { [266] = {
        { key = "b11", slot = "ess", family = 1, spell = 101, known = true },
        { key = "b12", slot = "ess", family = 1, spell = 102, known = true },
    } } }
    config.listsData = assert(CDM.Codec.EncodeLists({specs = { [266] = { uti = { "b12" } } }, hidden = { [266] = { b11 = true } }}))
    local updated = S.CooldownManagerEditorContext(266, 9)
    assert(updated.records.b11.slot == nil and updated.records.b12.slot == "uti", "foreign picker used default homes")
    local saved = config.variantLists
    config.variantLists = assert(CDM.Codec.EncodeLists({ specs = { [266] = { uti = { "b11" } } } }))
    local variant = S.CooldownManagerEditorContext(266, 9)
    assert(variant.lists.replace[266].uti and variant.records.b11.slot == "uti" and variant.records.b12.slot ~= "uti",
        "foreign picker did not follow replacement homes")
    config.variantLists = saved
end
do
    -- "Glow the interrupt ..." has no look or layout of its own, still the Interrupts sample follows it at once.
    local kick = CDM.KEYS.ess.kickMark
    config.listsData = assert(CDM.Codec.EncodeLists({ specs = { [266] = { ess = { "s133" } } }, replace = { [266] = { ess = true } } }))
    local ctx = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    for _, on in ipairs({ true, false, true }) do
        config[kick] = on
        C.Settings.ReadViews(config, false, false)
        local holder = S.CooldownManagerRenderPreview(stage, "ess", 600, 200, ctx)
        S.CooldownManagerPreviewState(stage, "kick", nil, nil, kick)
        local lit = false
        for i = 1, holder.count do lit = lit or holder.icons[i].gReady == true end
        assert(lit == on, "the foreign Interrupts sample ignored the switch, wanted " .. tostring(on))
    end
    S.CooldownManagerReleasePreview(stage)
end
do
    -- Extended ShareCatalog deduplicates linked arrays, defaults, knownSpells, presetBases
    -- and identical spec row tables across profiles on load, detaching cleanly on editor read.
    local function SampleSpec()
        return {
            foreverBuild = "12.2",
            { key = "b11", name = "Bolt", slot = "ess", family = 1, spell = 101, texture = 1, known = true, hasAura = false, tail = false, linked = { 201, 202 } },
            { key = "b12", name = "Shield", slot = "def", family = 1, spell = 102, texture = 2, known = true, hasAura = true, tail = false, linked = { 201, 202 } },
            defaults = { ess = { "b11" }, def = { "b12" } },
            knownSpells = { [101] = true, [102] = false },
            presetBases = { [501] = 101 },
        }
    end
    local prevCatalog = NS.RootDB.cdmEditorCatalog
    local activeProfile = NS.Database.GetActiveProfileName()
    NS.RootDB.cdmEditorCatalog = {
        [activeProfile] = { [266] = SampleSpec() },
        OtherProfile = { [266] = SampleSpec() },
    }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Editor.lua"))("MSUF_Suite_CooldownManager", runtime)
    local cat = NS.RootDB.cdmEditorCatalog
    local specA, specB = cat[activeProfile][266], cat.OtherProfile[266]
    assert(specA == specB, "identical cdmEditorCatalog spec tables were not shared on load")
    assert(specA[1].linked == specA[2].linked, "identical linked spell arrays were not shared across rows")
    local ctx = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    assert(ctx and ctx.observed and cat[activeProfile][266] ~= cat.OtherProfile[266],
        "reading a shared spec catalog in the editor did not detach the active profile table")
    cat[activeProfile][266][1].linked[1] = 999
    assert(cat.OtherProfile[266][1].linked[1] == 201, "mutating a detached catalog row mutated another profile")
    -- Distinct foreverBuild strings and secret spec/linked fields stay isolated and safe.
    local specC, specD = SampleSpec(), SampleSpec()
    specC.foreverBuild, specD.foreverBuild = "a,b", "a"
    local secretSpec, secretLinked = {}, { 999 }
    local realPublic = runtime.Suite.Public
    runtime.Suite.Public = function(v) return v ~= secretSpec and v ~= secretLinked and realPublic(v) end
    NS.RootDB.cdmEditorCatalog = {
        [activeProfile] = { [266] = secretSpec, [265] = specC },
        OtherProfile = { [266] = specD },
    }
    specC[1].linked = secretLinked
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Editor.lua"))("MSUF_Suite_CooldownManager", runtime)
    assert(NS.RootDB.cdmEditorCatalog[activeProfile][265] ~= NS.RootDB.cdmEditorCatalog.OtherProfile[266],
        "distinct foreverBuild specs were falsely shared")
    local secCtx = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    assert(secCtx ~= nil, "SavedCatalog failed on secret spec entry")
    NS.RootDB.cdmEditorCatalog[activeProfile][266] = specC
    local secLinkedCtx = S.CooldownManagerEditorContext(266, 9, "WARLOCK")
    assert(secLinkedCtx ~= nil, "SavedCatalog failed on secret row.linked")
    runtime.Suite.Public = realPublic
    NS.RootDB.cdmEditorCatalog = prevCatalog
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Editor.lua"))("MSUF_Suite_CooldownManager", runtime)
end
print("CDM foreign runtime preview: saved order, aura family, selected overrides, isolation and warm cache passed")
