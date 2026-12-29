-- The bag window's edge grips in the Bags preview change what is drawn: the
-- sample fits its rows to the contents or fills the screen, so the stored rows
-- are not where a drag starts (the live grip counts the drawn ones as well).
-- Real files: the Bags runtime, its preview, BagsPreviewFields.lua and Menu/PreviewResize.lua.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

local function Menu(W)
    local P = { S = W.S, Suite = W.NS, PreviewConfig = W.S.Config, W = {}, catalog = { bags = W.NS.SuiteCatalog.bags },
        T = { colors = { text = { 1, 1, 1 }, accent = { 1, 1, 1 } } }, HM = { SkipHistoryCheckpoint = function() end } }
    function P.Tr(text) return text end
    function P.Combat() return false end
    function P.RuleEnabled() return true end
    function P.Get(id, key) return W.S.Config(id)[key] end
    function P.SetMany(id, values) return W.S.SetMany(id, values) end
    function P.StylePreviewFont() end
    function P.SetTranslatedText(label, text) label:SetText(text) end
    function P.HM.SetFixedPreviewHeight() end
    function P.T.Font(parent) return parent:CreateFontString(nil, "OVERLAY") end
    function P.Text(parent, text, x, y, width)
        local label = parent:CreateFontString(nil, "OVERLAY")
        label:SetText(text)
        label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        label:SetSize(width, 12)
        return label
    end
    P.M = { AddTooltip = function() end, TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end }
    -- The harness knows the scaled rectangle; the client also gives it in the region's own units.
    local Widget = getmetatable(UIParent).__index
    function Widget:GetRect()
        local left, bottom, width, height = self:GetScaledRect()
        local scale = self:GetEffectiveScale()
        if left then return left / scale, bottom / scale, width / scale, height / scale end
    end
    for _, file in ipairs({ "Menu/Workspace", "Menu/PreviewInteraction", "Menu/PreviewCanvas", "Menu/PreviewResize",
        "Pages/Bags/BagsPreview", "Pages/Bags/BagsPreviewList", "Pages/Bags/BagsPreviewReagent", "Pages/Bags/BagsLooks",
        "Pages/Bags/BagsPreviewFields" }) do
        assert(loadfile(root .. "/MSUF_Suite_Options/" .. file .. ".lua"))("Options", P)
    end
    return P
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local W = H.New(root, { client = client, catalogPresentation = true })
    local P, config = Menu(W), W.config
    local header = CreateFrame("Frame", nil, UIParent)
    header:SetSize(1000, 700)
    header:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    local ui = { width = 1000, selected = "bags", header = header, Focus = function() return true end,
        ctx = { wrapper = CreateFrame("Frame", nil, UIParent), refreshers = {} } }
    P.BuildBagsMenuPreview(ui)
    local preview = ui.bagsPreview
    local drawn = preview.geometry
    local grips = P.BagsPreviewFields.Grips({ frame = header, preview = preview, selectedPart = "window", selected = "bags" })

    -- Drags one edge by whole cells; returns the drawn and stored size from before.
    local function Drag(point, columns, rows)
        ui.refreshPreview()
        local before = { rows = drawn.rows, columns = drawn.columns, stored = config.inventoryColumns }
        assert(grips:Attach(preview.window), "the window has no grips")
        local grip
        for _, candidate in ipairs(grips.grips) do if candidate.point == point then grip = candidate end end
        local cell = 40 * preview.content:GetEffectiveScale()
        W.mouseX, W.mouseY, W.mouseDown = 500, 500, true
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        W.mouseX, W.mouseY = 500 + columns * cell, 500 - rows * cell
        grip:GetScript("OnUpdate")(grip)
        W.mouseDown = false
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        ui.refreshPreview()
        return before
    end
    local function Expect(label, rows, columns, storedColumns)
        label = client .. ", " .. label
        assert(drawn.rows == rows and config.inventoryRows == rows,
            ("%s: %d rows drawn, %d stored, expected %d"):format(label, drawn.rows, config.inventoryRows, rows))
        assert(drawn.columns == columns and config.inventoryColumns == (storedColumns or columns),
            ("%s: %d columns drawn, %d stored"):format(label, drawn.columns, config.inventoryColumns))
        assert(config.autoSizeWindow == false and config.panelFullHeight == false, label .. ": the window keeps an automatic height")
    end
    local function Defaults(changes)
        local values = { inventoryRows = 10, inventoryColumns = 12, autoSizeWindow = true, panelFullHeight = false }
        for key, value in pairs(changes or {}) do values[key] = value end
        assert(W.S.SetMany("bags", values))
    end

    Defaults({ inventoryRows = 12 })
    ui.refreshPreview()
    assert(drawn.rows < 12, "fixture: the sample is not fitted to its contents")
    local before = Drag("BOTTOM", 0, 1)
    Expect("bottom edge down by one row", before.rows + 1, before.columns)
    before = Drag("BOTTOM", 0, -1)
    Expect("bottom edge up by one row", before.rows - 1, before.columns)
    Defaults()
    before = Drag("RIGHT", 1, 0)
    Expect("right edge out by one column", before.rows, before.columns + 1)
    Defaults({ panelFullHeight = true, inventoryRows = 6 })
    before = Drag("RIGHT", 1, 0)
    assert(before.rows > 6, "fixture: the sample does not fill the screen")
    Expect("right edge out at full height", before.rows, before.columns + 1)

    -- A narrow screen cuts the columns; a height drag must not store the cut.
    Defaults()
    W.screenWidth = 480
    before = Drag("BOTTOM", 0, 1)
    assert(before.columns < before.stored, "fixture: the screen does not cut the columns")
    Expect("bottom edge on a narrow screen", before.rows + 1, before.columns, before.stored)
end
print("bags preview grips: a drag starts at the drawn rows and columns on both clients")
