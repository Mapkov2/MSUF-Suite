local _, P = ...
local E, ID = {}, "chat"
P.ChatPreviewLinks = E
-- One key per header tool, in Toolbar.lua's TOOLS order: new, copy, lock, settings.
local TOOL_KEYS = { "headerToolbar", "copyMessages", "toolbarLocked", "look" }

-- Each header tool, the resize grip and the clock select their part
-- (ChatPreviewMeta.handles[key].part; ChatEditorPreview.lua).
local function Link(ui, region, key, slot)
    if not region then return end
    ui.extraLinks = ui.extraLinks or {}
    local handle = ui.extraLinks[slot or region]
    if not handle then
        local rule = P.catalog[ID].rules[key]
        -- The full-width band sits behind the draggable tab group (4), individual tabs (5) and tools (6).
        local band = region == ui.parts.styleStrip
        handle = ui.addHandle(ui, region, { control = key, section = rule.section, label = band and "Header" or rule.label },
            band and 3 or 6)
        ui.extraLinks[slot or region] = handle
    end
    -- FontString visibility does not propagate to a sibling hit frame.
    handle:SetShown(region:IsShown())
end

function E.Refresh(ui)
    local parts = ui.parts
    Link(ui, parts.styleStrip, "headerOpacity")
    if parts.toolbar then
        local toolbar = parts.toolbar
        for index, button in ipairs(toolbar.buttons) do
            if index == 2 and toolbar.separate then
                Link(ui, button, "headerToolbar", "search")
                if ui.extraLinks[button] then ui.extraLinks[button]:Hide() end
            else
                Link(ui, button, TOOL_KEYS[index])
                if index == 2 and ui.extraLinks.search then ui.extraLinks.search:Hide() end
            end
        end
        if toolbar.separate then
            for _, entry in ipairs(toolbar.social) do Link(ui, entry.button, "headerToolbar") end
        end
    end
    Link(ui, parts.resizeGrip, "lockWindowSize")
    Link(ui, parts.visual and parts.visual.headerClock, "headerClock")
end
