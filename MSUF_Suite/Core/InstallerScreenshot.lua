local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
local Shot = {}
Suite.InstallerScreenshot = Shot
local A, Text = Suite.InstallerAppearance, Suite.Text
local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\"
local DESIGN = "The design reference; use Layout to preview your MSUF settings."
local EXTERNAL = "Reference images from another UI; use Layout to preview your MSUF settings."
local GALLERIES = {
    modernDark = {
        { art = MEDIA .. "ModernDarkLayout.tga", ratio = 16 / 9, bottom = 576 / 1024,
            title = "Layout reference", note = DESIGN },
        { art = MEDIA .. "ModernDarkPreview.tga", ratio = 2559 / 1439, bottom = 1152 / 2048,
            title = "Modern Dark - in-game screenshot", inGame = true,
            note = "An example character; use Layout to preview your module and frame colors." },
    },
    wayfarer = {
        { art = MEDIA .. "WayfarerPreview.tga", ratio = 2552 / 1204, bottom = 483 / 512,
            title = "Wayfarer - layout reference", note = DESIGN },
    },
    blizzard = {
        { art = MEDIA .. "BlizzardPreviewSolo.tga", ratio = 2560 / 1072, bottom = 429 / 512,
            title = "MSUF Blizzard - layout reference", note = EXTERNAL },
        { art = MEDIA .. "BlizzardPreviewGroup.tga", ratio = 2560 / 1072, bottom = 429 / 512,
            title = "MSUF Blizzard - layout reference", note = EXTERNAL },
    },
}

local function Paint(texture, spec)
    texture:SetTexture(spec.art)
    texture:SetTexCoord(0, 1, 0, spec.bottom)
end

local function Picture(parent)
    local texture = PixelLayoutRegion(parent:CreateTexture(nil, "ARTWORK"))
    texture:SetAllPoints(parent)
    return texture
end

local function Enlarge(panel)
    local spec, zoom = panel.screenshotSpec, panel.screenshotZoom
    if not spec or Suite.InCombat() then return end
    if not zoom then
        zoom = PixelLayoutRegion(CreateFrame("Frame", "MSUFSuiteScreenshotFrame", UIParent))
        panel.screenshotZoom = zoom
        zoom:SetFrameStrata("DIALOG")
        zoom:SetFrameLevel(600)
        zoom:EnableMouse(true)
        zoom:SetPoint("CENTER", UIParent, "CENTER")
        zoom.chrome = A.Panel(zoom, 0, 0, 1, 1)
        zoom.chrome:SetAllPoints(zoom)
        zoom.title = A.Label(zoom, "GameFontNormal", 16, -12, 500, 24, "section")
        zoom.picture = PixelLayoutRegion(CreateFrame("Frame", nil, zoom))
        zoom.picture:SetPoint("TOPLEFT", zoom, "TOPLEFT", 16, -44)
        zoom.art = Picture(zoom.picture)
        local function Close() zoom:Hide() end
        zoom.close = A.Button(zoom, 16, 12, 140, Text("Close"), Close)
        panel:HookScript("OnHide", Close)
        -- Consume Escape here before it reaches the installer in UISpecialFrames.
        local host = Suite.PreviewKit.NewHost(nil, { frame = zoom })
        Suite.PreviewKit.Handles(host, { escape = Close })
        Suite.Client.AttachControllerWindow(zoom)
    end
    local width = math.max(1, math.min(1200, UIParent:GetWidth() - 64,
        (UIParent:GetHeight() - 144) * spec.ratio))
    zoom:SetSize(width + 32, width / spec.ratio + 96)
    zoom.picture:SetSize(width, width / spec.ratio)
    zoom.title:SetWidth(width)
    zoom.title:SetText(Text(spec.title))
    Paint(zoom.art, spec)
    zoom:SetPropagateKeyboardInput(true)
    zoom:Show()
    Suite.Client.ResumeControllerWindow(zoom)
end

function Shot.Build(panel, refresh)
    panel.showLayout, panel.screenshotZoom = false, false
    panel.screenshotIndex = 1
    panel.screenshot = PixelLayoutRegion(CreateFrame("Button", nil, panel))
    panel.screenshot.art = Picture(panel.screenshot)
    panel.screenshot:SetScript("OnClick", function() Enlarge(panel) end)
    panel.screenshot:Hide()
    panel.screenshotToggle = A.Button(panel, 162, 350, 126, Text("Layout"), function()
        panel.showLayout = not panel.showLayout
        refresh()
    end)
    panel.screenshotNext = A.Button(panel, 176, 134, 150, Text("Next image"), function()
        local gallery = panel.screenshotGallery
        if not gallery or #gallery < 2 then return end
        panel.screenshotIndex = panel.screenshotIndex % #gallery + 1
        refresh()
    end)
    panel.screenshotToggle:Hide()
    panel.screenshotNext:Hide()
end

function Shot.Show(panel, layout, options)
    local gallery = GALLERIES[layout]
    if panel.screenshotLayout ~= layout then panel.screenshotIndex = 1 end
    panel.screenshotLayout = layout
    panel.screenshotGallery = gallery
    local spec = gallery and gallery[panel.screenshotIndex]
    panel.screenshotSpec = spec
    local available = spec ~= nil and options and options.layoutStep == true
    local showing = available and not panel.showLayout
    panel.screenshotToggle:SetShown(available)
    panel.title:SetWidth(available and 142 or 184)
    local width = available and 30 or 120
    local plus = panel.zoomIn
    plus:ClearAllPoints()
    plus:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 326 - width, 350)
    plus:SetWidth(width)
    plus.caption:SetWidth(width)
    plus.caption:SetText(available and "+" or "+  " .. Text("Zoom in"))
    plus:SetShown(not showing)
    panel.screenshotToggle.caption:SetText(Text(showing and "Layout" or "Screenshot"))
    panel.screenshot:SetShown(showing)
    panel.screenshotNext:SetShown(showing and #gallery > 1)
    panel.canvas:SetShown(not showing)
    if panel.screenshotZoom then panel.screenshotZoom:Hide() end
    if showing then
        local imageWidth = math.min(312, 175.5 * spec.ratio)
        panel.screenshot:ClearAllPoints()
        panel.screenshot:SetPoint("TOPLEFT", panel, "TOPLEFT", 14 + (312 - imageWidth) / 2, -44)
        panel.screenshot:SetSize(imageWidth, imageWidth / spec.ratio)
        Paint(panel.screenshot.art, spec)
        panel.viewport:SetText(Text(spec.inGame and "In-game screenshot" or "Layout reference"))
        panel.frameSource:SetText(Text(Suite.InstallerProfiles.LayoutName(layout)))
        panel.info:SetText(Text("Click the screenshot to enlarge."))
        panel.note:SetText(Text(spec.note))
    end
end
