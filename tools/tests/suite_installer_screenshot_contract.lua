local root = assert(arg[1])
local H = assert(loadfile(root .. "/tools/tests/suite_installer_harness.lua"))()
-- A propagated Escape reaches CloseSpecialWindows, which hides every visible
-- UISpecialFrames entry, including the installer underneath the picture.
local function CheckEscape(window, panel)
    local zoom = panel.screenshotZoom
    local oldFocus, focus = GetCurrentKeyBoardFocus
    if rawget(zoom, "propagating") == nil then
        zoom.propagating = true
        function zoom:SetPropagateKeyboardInput(value)
            assert(not H.combat, "changed keyboard propagation during combat")
            self.propagating = value
        end
    end
    assert(zoom.propagating, "reopened picture still consumes keyboard input")
    local function Key(key)
        local handler = zoom:GetScript("OnKeyDown")
        if handler then handler(zoom, key) end
    end
    GetCurrentKeyBoardFocus = function() return focus end
    H.combat = true
    Key("A")
    assert(zoom.propagating, "keyboard input blocked when combat started")
    H.combat = false
    focus = { IsObjectType = function(_, kind) return kind == "EditBox" end }
    Key("ESCAPE")
    assert(zoom.propagating and zoom:IsShown(), "screenshot stole Escape from a text field")
    focus = nil
    Key("A")
    assert(zoom.propagating and zoom:IsShown(), "screenshot consumed ordinary input")
    Key("ESCAPE")
    if zoom.propagating then
        for _, name in ipairs(UISpecialFrames) do
            local frame = _G[name]
            if frame and frame:IsShown() then frame:Hide() end
        end
    end
    GetCurrentKeyBoardFocus = oldFocus
    assert(not zoom.propagating and window:IsShown() and not zoom:IsShown() and panel.screenshot:IsShown(),
        "Escape must return to the picture without closing setup")
end

local function CheckImage(name, spec)
    local file = assert(io.open(root .. "/MSUF_Suite/Media/" .. name .. ".tga", "rb"))
    local header = assert(file:read(18))
    file:close()
    local x, xx, y, yy = header:byte(13, 16)
    local width, height = x + 256 * xx, y + 256 * yy
    assert(spec.bottom > 0 and spec.bottom <= 1 and math.abs(width / spec.ratio - height * spec.bottom) < 1,
        name .. " crop or aspect does not match the texture")
end

local function CheckGallery(w, p)
    local images = {
        { "modernDark", "ModernDarkLayout", "ModernDarkPreview" },
        { "blizzard", "BlizzardPreviewSolo", "BlizzardPreviewGroup" },
        { "wayfarer", "WayfarerPreview" },
    }
    for _, row in ipairs(images) do
        w[row[1]].scripts.OnClick()
        assert(p.screenshot:IsShown() and not p.canvas:IsShown() and p.screenshotIndex == 1)
        assert(#p.screenshotGallery == #row - 1, "cover each gallery image in this test")
        assert(p.screenshotNext:IsShown() == (#row > 2), "wrong Next image availability")
        for i = 2, #row do
            local art = p.screenshot.art
            assert(art.texture:match(row[i] .. "%.tga$"), "image belongs to a different preset")
            CheckImage(row[i], p.screenshotSpec)
            p.screenshot.scripts.OnClick()
            local zoom = p.screenshotZoom
            assert(zoom:IsShown() and zoom.art.texture == art.texture and zoom.art.texCoords[4] == art.texCoords[4])
            assert(math.abs(zoom.picture:GetWidth() / zoom.picture:GetHeight() - p.screenshotSpec.ratio) < .001)
            CheckEscape(w, p)
            assert(p.screenshotIndex == i - 1 and p.screenshot.art.texture == zoom.art.texture)
            if p.screenshotNext:IsShown() then p.screenshotNext.scripts.OnClick() end
        end
        assert(p.screenshotIndex == 1, "gallery did not wrap to its first image")
        w.preMidnight.scripts.OnClick()
        assert(p.canvas:IsShown() and not p.screenshot:IsShown() and not p.screenshotNext:IsShown())
    end
end

for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever })
    assert(Suite.Installer.Open())
    local w = MSUFSuiteInstallFrame
    w.next.scripts.OnClick()
    w.modernDark.scripts.OnClick()
    local p = w.layoutPreview
    assert(p.screenshot:IsShown() and not p.canvas:IsShown(), "Modern Dark has no layout screenshot")
    assert(rawget(p, "zoomIn") and not p.zoomIn:IsShown(), "layout zoom overlaps the screenshot switch")
    assert(p.screenshot.art.texture:match("ModernDarkLayout%.tga$") and p.screenshotNext:IsShown())
    assert(p.screenshot.art.texCoords[4] == 576 / 1024 and p.viewport:GetText() == Suite.Text("Layout reference"))
    p.screenshotNext.scripts.OnClick()
    assert(p.screenshot.art.texture == "Interface\\AddOns\\MSUF_Suite\\Media\\ModernDarkPreview.tga")
    assert(p.screenshot.art.texCoords[4] == 1152 / 2048, "padded backing leaked into the image")
    assert(math.abs(p.screenshot:GetWidth() / p.screenshot:GetHeight() - 2559 / 1439) < .0001)
    p.screenshot.scripts.OnClick()
    local zoom = p.screenshotZoom
    assert(zoom:IsShown() and zoom.art.texture == p.screenshot.art.texture)
    assert(zoom:GetWidth() <= UIParent:GetWidth() - 32 and zoom:GetHeight() <= UIParent:GetHeight() - 32)
    CheckEscape(w, p)
    assert(p.screenshotIndex == 2, "Escape reset the current picture")
    H.combat = true
    p.screenshot.scripts.OnClick()
    assert(not zoom:IsShown(), "opened image zoom in combat")
    H.combat = false
    p.screenshot.scripts.OnClick()
    assert(zoom:IsShown())
    zoom.close.scripts.OnClick()
    assert(not zoom:IsShown())
    p.screenshotToggle.scripts.OnClick()
    assert(not p.screenshot:IsShown() and p.canvas:IsShown(), "interactive layout was removed")
    assert(p.zoomIn:IsShown() and p.screenshotToggle.point[4] + p.screenshotToggle:GetWidth() < p.zoomIn.point[4])
    p.screenshotToggle.scripts.OnClick()
    p.screenshot.scripts.OnClick()
    w.next.scripts.OnClick()
    assert(not zoom:IsShown() and not p.screenshot:IsShown() and p.canvas:IsShown(), "modules show a stale screenshot")
    assert(not p.screenshotToggle:IsShown())
    w.next.scripts.OnClick()
    assert(p.canvas:IsShown(), "frame color selection lost its interactive preview")
    w.back.scripts.OnClick()
    w.back.scripts.OnClick()
    assert(p.screenshot:IsShown() and p.screenshotIndex == 2, "Back reset the chosen screenshot")
    w.preMidnight.scripts.OnClick()
    assert(not p.screenshot:IsShown() and p.canvas:IsShown(), "another preset shows Modern Dark art")
    w.wayfarer.scripts.OnClick()
    assert(p.screenshot:IsShown() and p.screenshot.art.texture:match("WayfarerPreview%.tga$"))
    assert(p.screenshot.art.texCoords[4] == 483 / 512)
    assert(p.viewport:GetText() == Suite.Text("Layout reference"))
    assert(p.screenshot:GetWidth() / p.screenshot:GetHeight() == p.screenshotSpec.ratio)
    p.screenshotToggle.scripts.OnClick()
    assert(p.canvas:IsShown() and not p.screenshot:IsShown())
    p.screenshotToggle.scripts.OnClick()
    w.modernDark.scripts.OnClick()
    UIParent:SetSize(640, 360)
    p.screenshot.scripts.OnClick()
    assert(zoom:GetWidth() <= 608 and zoom:GetHeight() <= 328, "zoom clips a small viewport")
    zoom.close.scripts.OnClick()
    p.screenshotToggle.scripts.OnClick()
    p.zoomIn.scripts.OnClick()
    assert(p.zoom:IsShown() and p.canvas:GetWidth() <= 640 and p.canvas:GetHeight() <= 308
        and p.canvas:GetWidth() > 312 and math.abs(p.zoom:GetScale() * w:GetScale() - 1) < .001,
        "compact setup clipped or double-scaled the enlarged layout")
    w:Hide()
    assert(not p.zoom:IsShown(), "closing setup orphaned the layout")
    assert(Suite.Installer.Open())
    w.next.scripts.OnClick()
    w.modernDark.scripts.OnClick()
    p.screenshot.scripts.OnClick()
    assert(zoom:IsShown() and not p.zoom:IsShown())
    CheckGallery(w, p)
    -- Simulate adding a portrait-format image to a single-image preset.
    w.wayfarer.scripts.OnClick()
    local gallery = p.screenshotGallery
    gallery[2] = { art = gallery[1].art, ratio = 3 / 4, bottom = 1, title = gallery[1].title, note = gallery[1].note }
    Suite.Installer.Refresh()
    assert(p.screenshotNext:IsShown())
    p.screenshotNext.scripts.OnClick()
    assert(p.screenshotIndex == 2 and p.screenshot:GetHeight() <= 175.5
        and p.screenshot:GetWidth() / p.screenshot:GetHeight() == 3 / 4
        and p.screenshot.point[4] + p.screenshot:GetWidth() / 2 == 170, "portrait thumbnail clipped or stretched")
    p.screenshot.scripts.OnClick()
    assert(zoom:GetHeight() <= 328 and zoom.picture:GetWidth() / zoom.picture:GetHeight() == 3 / 4)
    CheckEscape(w, p)
    p.screenshotNext.scripts.OnClick()
    gallery[2] = nil
    Suite.Installer.Refresh()
    assert(not p.screenshotNext:IsShown())
    w.modernDark.scripts.OnClick()
    p.screenshot.scripts.OnClick()
    w:Hide()
    assert(not zoom:IsShown(), "closing setup orphaned the screenshot")
    assert(Suite.RootDB.installation.status == "pending", "preview changed installation state")
    assert(#H.reported == 0, table.concat(H.reported, "\n"))
end
print("Installer galleries, image crops, zoom, Escape, navigation and interactive colors passed")
