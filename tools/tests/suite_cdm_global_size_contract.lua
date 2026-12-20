local root = assert(arg[1])
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
local cfg, CDM = S.Config(ID), Suite.CDM
local function Near(x, y) return math.abs(x - y) < 1e-8 end
local function CheckZoomRule(key, default, min)
    local rule = assert(S.catalog[ID].rules[key], key)
    assert(rule.default == default and rule.min == min and rule.max == 30 and rule.step == 1, key)
    for n = min, 30 do assert(S.CheckProfileValue(rule, n) == n, key .. " rejects " .. n) end
end
CheckZoomRule("globalZoom", 8, 0)
CheckZoomRule("assistIconZoom", -1, -1)
for _, slot in ipairs(CDM.SLOTS) do CheckZoomRule(slot.key .. "_zoom", -1, -1) end
local old = { ess_zoom = 8, uti_zoom = 0, buf_zoom = 17, c1_zoom = 8, assistIconZoom = 11 }
local profile = { suite = { schema = 1, revision = S.MigrationRevision, modules = { cooldownManager = old } } }
S.Normalize(profile)
assert(old.globalScale == 100 and old.globalZoom == 8 and old.ess_zoom == -1 and old.c1_zoom == -1)
assert(old.uti_zoom == 0 and old.buf_zoom == 17 and old.assistIconZoom == 11)
old.ess_zoom, old.globalZoom = 8, 24
S.Normalize(profile)
assert(old.ess_zoom == 8 and old.globalZoom == 24, "an explicit 8 must survive reloading")
do
    local mixed = { globalZoom = 25, ess_zoom = 0, uti_zoom = 6, buf_zoom = 6, def_zoom = 6, ext_zoom = 6, c2_zoom = 6 }
    local edited = { ess_zoom = true, c2_zoom = true }
    local p = { suite = { schema = 1, revision = 45, modules = { cooldownManager = mixed },
        moduleState = { cooldownManager = { edited = edited } } } }
    S.Normalize(p)
    assert(mixed.globalZoom == 25 and mixed.ess_zoom == 0 and mixed.c2_zoom == 6 and mixed.uti_zoom == -1 and mixed.buf_zoom == -1)
    mixed.uti_zoom, mixed.buf_zoom, mixed.ess_zoom, mixed.globalZoom = 6, 6, 6, 12
    S.Normalize(p)
    assert(mixed.ess_zoom == 6 and mixed.uti_zoom == 6 and mixed.buf_zoom == 6, "repeated normalization lost saved zoom")
end
-- Existing layouts shipped with the same zoom written to several bars.
-- The first global slider also saved globalZoom while leaving those copies.
for _, baseline in ipairs({ 6, 7 }) do
    for _, existing in ipairs({ false, true }) do
        local common = { ess_zoom = baseline, uti_zoom = baseline, buf_zoom = baseline,
            def_zoom = baseline, ext_zoom = existing and -1 or 8, c1_zoom = 0, c2_zoom = 17,
            globalZoom = existing and 26 or nil }
        local p = { suite = { schema = 1, revision = 45, modules = { cooldownManager = common } } }
        S.Normalize(p)
        assert(common.globalZoom == (existing and 26 or baseline), "wrong shared zoom on migration")
        for _, key in ipairs({ "ess_zoom", "uti_zoom", "buf_zoom", "def_zoom", "ext_zoom" }) do
            assert(common[key] == CDM.INHERIT_ZOOM, key .. " blocks the shared slider")
        end
        assert(common.c1_zoom == 0 and common.c2_zoom == 17, "local exceptions lost")
        common.ess_zoom, common.uti_zoom, common.buf_zoom = baseline, baseline, baseline
        S.Normalize(p)
        assert(common.ess_zoom == baseline and common.uti_zoom == baseline and common.buf_zoom == baseline)
    end
end
module.config, module.context, module.active = cfg, S.NewContext(ID), true
module:Enable()
Run()
S.states[ID].active = true
local function Edit(changes)
    for k, v in pairs(changes) do cfg[k] = v end
    module:Refresh()
    Run()
end
local bars, views = C.bars, C.views
Edit({ ess_size = 40, ess_height = 100, ess_x = 12, ess_y = -80, ess_spacing = 4, ess_laterSize = 32,
    ess_cdSize = 14, uti_gap = 4, buf_gap = 6, bar_barWidth = 0, bar_barHeight = 20, uti_zoom = 0, c2_zoom = 8 })
local icon
for _, entry in pairs(C.entries) do
    if entry.slot == "ess" and entry.icon then icon = entry.icon break end
end
local original, crop = icon.tex.SetTexCoord
icon.tex.SetTexCoord = function(self, l, r, t, b)
    crop = l
    return original(self, l, r, t, b)
end
local anchors = AnchorEvents()
for _, mode in ipairs({ "plain", "border", "timer" }) do
    local prior = -1
    for n = 0, 30 do
        crop = nil
        Edit({ globalZoom = n, ess_showIconBorder = mode == "border", ess_cooldownDuration = mode == "timer" })
        assert(crop and crop > prior, mode .. " unchanged texture at " .. n)
        if n == 0 then assert(crop == (mode == "border" and 0 or .0625)) end
        assert(icon.border == (mode == "border" and cfg.ess_border or 0))
        if n == 6 and mode == "border" then assert(Near(crop,.07),"square icons should trim the painted rim at zoom 6") end
        if n == 8 then assert(Near(crop,.08),"standard crop must remain stable when toggling borders") end
        if n == 30 then assert(Near(crop, .15)) end
        assert(views.uti.zoom == 0 and views.c2.zoom == 8 and views.bar.zoom == n and C.state.assistIconZoom == n)
        prior = crop
    end
end
Edit({ ess_cooldownDuration = false, ess_zoom = 3, globalZoom = 18 })
assert(views.ess.zoom == 3 and views.buf.zoom == 18)
local style, layout = views.ess.styleGen, views.ess.layoutGen
local zoomCalls, calculate = 0, CDM.IconCrop
CDM.IconCrop = function(...) zoomCalls = zoomCalls + 1 return calculate(...) end
Edit({ globalZoom = 19 })
assert(views.ess.styleGen == style and views.ess.layoutGen == layout and views.buf.zoom == 19)
zoomCalls = 0
Edit({ ess_zoom = 0 })
assert(zoomCalls == 1 and views.ess.layoutGen == layout and views.ess.styleGen == style + 1)
for i = 1, 1000 do assert(C.Const.Crop(views.ess, 36, 36) == .0625) end
Edit({})
assert(zoomCalls == 1 and views.ess.styleGen == style + 1, "recalculated zoom without a style change")
CDM.IconCrop = calculate
Edit({ ess_zoom = -1, globalZoom = 8 })
assert(views.ess.zoom == 8 and AnchorEvents() == anchors, "zoom must not notify anchor consumers")
-- Every built-in and custom slot, including disabled ones, supports
-- an explicit zero and pinning the exact value of the global slider.
for _, slot in ipairs(CDM.SLOTS) do
    local key, view = CDM.KEYS[slot.key].zoom, views[slot.key]
    local original, layout = cfg[key], view.layoutGen
    Edit({ [key] = 8 })
    Edit({ globalZoom = 30 })
    assert(view.zoom == 8, key .. " lost a matching override")
    Edit({ [key] = 0 })
    assert(view.zoom == 0 and view.iconCrop == .0625, key .. " lost zero")
    Edit({ [key] = -1 })
    assert(view.zoom == 30 and Near(view.iconCrop, .15) and view.layoutGen == layout, key .. " failed to inherit")
    Edit({ globalZoom = 8, [key] = original })
end
assert(AnchorEvents() == anchors and PendingTimers() == 0, "zoom triggered layout work")

-- A host that snapshots each exported edge when the event arrives must
-- see the new dimensions, including the last bar in the attachment chain.
local player = New("Frame", UIParent, "MSUF_player")
MSUF_player = player
player.rect = { 80, 160, 200, 40 }
MSUF_DB = { general = { anchorToCooldown = true } }
MSUF_GetSuiteCooldownAnchor = Suite.CooldownManager.GetAnchorFrame
Edit({ c1_on = true, c1_kind = 3, c1_anchor = 14, c1_barWidth = 0, c1_gap = 4, c1_y = 0, c1_x = 0 })
local source = { ess = "EssentialCooldownViewer", uti = "UtilityCooldownViewer", buf = "BuffIconCooldownViewer" }
local sent, width, height = EventRegistry.TriggerEvent, {}, {}
EventRegistry.TriggerEvent = function(self, event, ...)
    if event == ANCHOR_EVENT then
        for slot, name in pairs(source) do
            local f = assert(MSUF_GetSuiteCooldownAnchor(name))
            assert(f.point[1] == "ALL" and f.point[2] == bars[slot].frame)
            width[slot], height[slot] = f.point[2]:GetWidth(), f.point[2]:GetHeight()
        end
    end
    return sent(self, event, ...)
end
local w, h = bars.ess.frame.w, bars.ess.frame.h
for _, n in ipairs({ 150, 50, 100 }) do
    local factor, events = n / 100, AnchorEvents()
    Edit({ globalScale = n })
    assert(AnchorEvents() == events + 1 and PendingTimers() == 0, "one settled scale notification")
    assert(width.ess == w * factor and height.ess == h * factor and height.buf == bars.buf.frame.h)
    assert(views.ess.laterSize == 32 * factor and views.ess.cdSize == 14 * factor)
    assert(views.ess.x == 12 and views.ess.y == -80 and cfg.ess_size == 40 and cfg.ess_spacing == 4)
    assert(bars.uti.aRel == bars.ess.attachSurface and bars.uti.aY == -4 * factor)
    assert(bars.buf.aRel == bars.uti.attachSurface and bars.buf.aY == -6 * factor)
    assert(bars.bar.frame.w == width.buf and views.bar.barHeight == 20 * factor, "do not double-scale matching widths")
    assert(bars.c1.frame.w == 200 and bars.c1.aX == 180 and bars.c1.aY == 160 - 4 * factor, "follow the player rectangle")
    assert(C.state.assistIconSize == cfg.assistIconSize * factor and C.state.pulseSize == cfg.pulseSize * factor)
    Edit({})
    assert(AnchorEvents() == events + 1, "unchanged refresh notified anchors")
end
-- Only square unskinned non-timer icons with an active border overlay take the flat-stroke crop.
do
    local K, KIND = C.Const, C.Const.KIND
    local cases = {
        { { kind = KIND.COOLDOWN, shape = K.SQUARE, showIconBorder = true, border = 1, zoom = 6 }, .07 },
        { { kind = KIND.AURA_ICON, shape = K.SQUARE, showIconBorder = true, border = 1, zoom = 6 }, .07 },
        { { kind = KIND.COOLDOWN, shape = K.SQUARE, showIconBorder = true, border = 2, zoom = 8 }, .08 },
        { { kind = KIND.COOLDOWN, shape = K.SQUARE, showIconBorder = true, border = 2, zoom = 0 }, 0 },
        { { kind = KIND.AURA_BAR, shape = K.SQUARE, showIconBorder = true, border = 2, zoom = 8 }, .08 },
        { { kind = KIND.AURA_BAR, shape = K.SQUARE, showIconBorder = true, border = 2, zoom = 0 }, .0625 },
        { { kind = KIND.COOLDOWN, cooldownDuration = true, showIconBorder = true, border = 2, zoom = 8 }, .08 },
        { { kind = KIND.COOLDOWN, cooldownDuration = true, showIconBorder = true, border = 2, zoom = 0 }, .0625 },
        { { kind = KIND.COOLDOWN, shape = "ROUNDED", showIconBorder = true, border = 2, zoom = 8 }, .08 },
        { { kind = KIND.COOLDOWN, shape = "ROUNDED", showIconBorder = true, border = 2, zoom = 0 }, .0625 },
        { { kind = KIND.COOLDOWN, shape = K.SQUARE, skin = { signature = "s" }, showIconBorder = true, border = 2, zoom = 8 }, .08 },
        { { kind = KIND.COOLDOWN, shape = K.SQUARE, skin = { signature = "s" }, showIconBorder = true, border = 2, zoom = 0 }, .0625 },
        { { kind = KIND.COOLDOWN, zoom = 8 }, .08 },
        { { kind = KIND.COOLDOWN, zoom = 0 }, .0625 },
    }
    for i, item in ipairs(cases) do
        assert(Near(K.IconCrop(item[1]), item[2]), "IconCrop case " .. i .. " got " .. tostring(K.IconCrop(item[1])))
    end
end
Edit({ ess_anchor = 14, globalScale = 125 })
assert(C.Layout.FrameTarget("ess") == nil, "the host following Essential must not pull it into a cycle")
NoOnUpdate()
print("CDM global zoom, scaling, attachment chains and host notifications passed")
end)() end
]=], "------------------------------------------------------------------ enable: capture")
