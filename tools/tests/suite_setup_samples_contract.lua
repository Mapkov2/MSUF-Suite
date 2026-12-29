-- The sample cards of the setup's module browser (MSUF_Suite_Presets/SampleScenes.lua) with the catalog's defaults:
-- what a card uses as a color is one. Suite.RGB answers white for anything else, an inherited ("") color included.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")

for _, forever in ipairs({ false, true }) do
    local suite = H.Setup({ root = root, forever = forever })
    C_AddOns.LoadAddOn("MSUF_Suite_Presets")
    local samples, rgb, wrong = assert(suite.Presets.samples), suite.RGB, nil
    suite.RGB = function(hex)
        if hex ~= nil and not (type(hex) == "string" and hex:match("^%x%x%x%x%x%x$")) then wrong = tostring(hex) end
        return rgb(hex)
    end
    for _, id in ipairs({ "characterPanel", "characterExtras", "characterUpgradeWindow", "tooltipDetails", "tooltipAppearance",
        "tooltipVisibility", "itemCounts" }) do
        local config = suite.CopyValue(suite.Defaults.suite.modules[id])
        for step = 0, 1 do
            local parent = CreateFrame("Frame")
            parent:SetSize(604, 178)
            samples.Example(samples.Canvas(parent), id, config, step, {})
            assert(not wrong, id .. " paints its card with \"" .. tostring(wrong) .. "\" as a color")
        end
    end
    suite.RGB = rgb
end
print("setup sample cards: every card color is a color")
