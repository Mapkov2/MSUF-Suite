local _, P = ...
local E, ID = {}, "chat"
P.ChatPreviewLinks = E
-- One key per header tool, in Toolbar.lua's TOOLS order: new, copy, lock, settings.
local TOOL_KEYS = { "headerToolbar", "copyMessages", "toolbarLocked", "look" }

-- Each header tool, the resize grip and the clock select their part
-- (ChatPreviewMeta.handles[key].part; ChatEditorPreview.lua).
local function Link(ui, region, key)
    if not region then return end
    ui.extraLinks = ui.extraLinks or {}
    local handle = ui.extraLinks[region]
    if not handle then
        local rule = P.catalog[ID].rules[key]
        handle = ui.addHandle(ui, region, { control = key, section = rule.section, label = rule.label }, 6)
        ui.extraLinks[region] = handle
    end
    -- FontString visibility does not propagate to a sibling hit frame.
    handle:SetShown(region:IsShown())
end

function E.Refresh(ui)
    local parts = ui.parts
    if parts.toolbar then
        for index, button in ipairs(parts.toolbar.buttons) do Link(ui, button, TOOL_KEYS[index]) end
    end
    Link(ui, parts.resizeGrip, "lockWindowSize")
    Link(ui, parts.visual and parts.visual.headerClock, "headerClock")
end
