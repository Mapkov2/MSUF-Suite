local _, P = ...
local R, ID = {}, "chat"
P.ChatPreviewPositions = R

-- Where Blizzard keeps the window while the Suite does not anchor it: the
-- live window's bottom left in its own units (a read-only replica of Chat's
-- C.CaptureWindowPosition; nothing is written to the live frame).
function R.NativeWindow()
    local frame, parent, Finite = ChatFrame1, UIParent, P.Suite.Finite
    local left, bottom, scale = frame:GetLeft(), frame:GetBottom(), frame:GetEffectiveScale()
    local uiLeft, uiBottom, uiScale = parent:GetLeft(), parent:GetBottom(), parent:GetEffectiveScale()
    if not (Finite(left) and Finite(bottom) and Finite(scale) and scale > 0 and Finite(uiLeft) and Finite(uiBottom)
        and Finite(uiScale) and uiScale > 0) then return nil end
    return left - uiLeft * uiScale / scale, bottom - uiBottom * uiScale / scale
end
function R.Initialize()
    if R.elements then return end
    R.elements = {
        -- The window's X/Y take the anchor like MSUF Edit Mode does: a move turns
        -- "Pin the main chat window to the bottom left" on in the same write.
        { prefix = "window", label = "Chat window", section = "window", control = "lockWindowPosition", lock = "lockWindowPosition" },
        { prefix = "messageText", label = "Message text", section = "text", control = "fontSize", followRegion = "lines" },
        { prefix = "tab", label = "Tabs", section = "tabs", control = "tabHeight", region = "tabGroup" },
        { prefix = "input", label = "Input line", section = "input", control = "inputWidth", region = "input" },
        { prefix = "copyButton", label = "Copy", section = "tools", control = "copyMessages", gate = "copyMessages" },
    }
    local ICON_LABELS = { "Friends", "Channels and voice", "Text to speech", "Chat menu", "Newest messages", "Dungeon portals", "Durability" }
    for index, label in ipairs(ICON_LABELS) do
        R.elements[#R.elements + 1] = { prefix = "sidebarButton" .. index, label = label, section = "sidebar",
            control = "sidebarButton" .. index .. "Moved", gate = "sidebarPanel", icon = index }
    end
    R.keys = {}
    for _, spec in ipairs(R.elements) do
        R.keys[spec.prefix .. "X"], R.keys[spec.prefix .. "Y"] = spec, spec
    end

    function R.Allowed(spec)
        if not spec.prefix then return false end
        local rule = P.catalog[ID].rules[spec.gate or spec.lock or spec.prefix .. "X"]
        return not P.Combat() and (not spec.gate or P.Get(ID, spec.gate) == true)
            and P.RuleEnabled(ID, rule)
            and (not spec.icon or P.Get(ID, "panelAlpha") > 0)
    end

    function R.Read(ui, spec)
        if not spec.prefix then return 0, 0 end
        if spec.lock and not P.Get(ID, spec.lock) then
            local x, y = R.NativeWindow()
            if x then return x, y end
        end
        if spec.icon and not P.Get(ID, spec.prefix .. "Moved") then
            local region, sidebar = ui.parts.icons[spec.icon], ui.parts.sidebar
            local x, y = region:GetCenter()
            local sx, sy = sidebar:GetCenter()
            if P.Suite.Finite(x) and P.Suite.Finite(y) and P.Suite.Finite(sx) and P.Suite.Finite(sy) then return x - sx, y - sy end
        end
        return P.Get(ID, spec.prefix .. "X"), P.Get(ID, spec.prefix .. "Y")
    end

    function R.Write(spec, x, y)
        if not R.Allowed(spec) or not P.Suite.Finite(x) or not P.Suite.Finite(y) then return false end
        local rules, values = P.catalog[ID].rules, {}
        for axis, value in pairs({ X = x, Y = y }) do
            local key = spec.prefix .. axis
            local rule = rules[key]
            if rule.step == 1 then value = math.floor(value + .5) end
            values[key] = math.max(rule.min, math.min(rule.max, value))
        end
        if spec.icon then values[spec.prefix .. "Moved"] = true end
        if spec.lock then values[spec.lock] = true end
        return P.SetMany(ID, values)
    end

    function R.Reset(spec)
        if not R.Allowed(spec) then return false end
        local rules, prefix = P.catalog[ID].rules, spec.prefix
        local values = { [prefix .. "X"] = rules[prefix .. "X"].default, [prefix .. "Y"] = rules[prefix .. "Y"].default }
        if spec.icon then values[prefix .. "Moved"] = false end
        -- As Edit Mode's reset: Blizzard places the window again.
        if spec.lock then values[spec.lock] = rules[spec.lock].default end
        return P.SetMany(ID, values)
    end

end

-- The X/Y keys are registry geometry (ChatRegistryData.lua): the editor's
-- search and old links select their element in the preview
-- (ChatEditorPreview.SelectInPreview); the exact values are the selection bar's.
