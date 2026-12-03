local _, P = ...
-- The inspector right of an interactive preview (Minimap, Damage meter and
-- Tooltips; Nameplates keeps its own, NameplatesInspector.lua): the selected
-- element, or the whole preview when nothing is selected, with where it
-- shows, and its basics. The basics are the sections' own rows: the same
-- getters, setters, gates and undo, without a second search identity, so
-- search and exact jumps keep leading to the section. "Open in all settings"
-- is the page's way to the complete section.
--
-- A page passes an adapter to P.ElementInspector.New(adapter) and exports the
-- Build, Refresh and RefreshCurrent that come back; each takes the page's host
-- (the table that owns `host.inspector`: the page's `ui` or `preview`).
--   required
--     elements   Current, Presence, On, Locked, ReasonText, Layer, GROUP_TITLE
--     texts      English: off ("not on"), previewOnly, whole (the title of the
--                whole preview), help (its help line); empty (no basics) is
--                the shared sentence unless given
--     bind       function(host) -> owner (what `elements` take), ctx, parent
--     rules      function(owner, def) -> rules, signature, keyFn (the basics
--                of the element, nil for the whole preview; "" is none)
--     openAll    function(owner, inspector) (the footer button)
--     id, page   the catalog module and page of the rules (the Grid rows; not
--                needed with `render`)
--   optional
--     wholeGroup function(owner) -> the group line of the whole preview
--     quiet      function(hiddenBy) -> true: the reason text says it alone
--     extra      function(def) -> one more fact line (translated), or nil
--     place      function(owner, inspector, y) -> y: page extras above the basics
--     handleFirst   the selected handle's label wins over the element's
--     rulesField    the inspector field that holds the rules (default "rules")
--     render        function(owner, panel, width, rules, inspector) -> y, instead
--                   of the Grid, for rules the Grid cannot build
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
-- Every region the inspector creates joins MSUF's pixel-perfect layout.
local PixelLayoutRegion = P.Suite.PixelLayoutRegion
local View, Panel = P.BasicsView, P.BasicsPanel
local Inspector = {}
P.ElementInspector = Inspector
local PAD, FACTS_TOP, GAP, LABEL, FOOTER = 12, 52, 10, 20, 36
Inspector.PAD, Inspector.GAP = PAD, GAP
local EMPTY_HELP = "No basic settings for this element."
local ALL_HELP = "Opens this element's settings below the preview or on its MSUF page."

-- What the element does in the preview: the facts under its title.
local function Describe(adapter, owner, def)
    local E, texts, lines = adapter.elements, adapter.texts, {}
    local presence = E.Presence(owner, def)
    local active, hiddenBy = E.On(owner, def)
    local locked = E.Locked(owner, def)
    if not active then
        if not (adapter.quiet and adapter.quiet(hiddenBy)) then lines[#lines + 1] = Tr(texts.off) end
        -- Another setting keeps it off: name it (a locked switch already says why).
        if hiddenBy ~= presence and type(locked) ~= "string" then lines[#lines + 1] = E.ReasonText(hiddenBy) end
    elseif not owner:LayerOn(def.key) then
        lines[#lines + 1] = Tr(texts.previewOnly)
    elseif not owner:LayerActive(def.key) then
        lines[#lines + 1] = Tr("Not shown in this sample.")
    end
    if type(locked) == "string" then lines[#lines + 1] = locked end
    local extra = adapter.extra and adapter.extra(def)
    if extra then lines[#lines + 1] = extra end
    return lines
end

-- The title of the selected part: the element's, or its handle's.
local function Label(adapter, layer, handle)
    local first, second = layer and layer.label, handle and handle._label
    if adapter.handleFirst then first, second = second, first end
    return first or second or ""
end

-- Title, group and facts; returns the y below them.
local function PaintHeader(adapter, owner, inspector, width, def, handle)
    local E, texts = adapter.elements, adapter.texts
    local color, title, group, lines = T.colors.accent or T.colors.text
    if def or handle then
        local layer = def and E.Layer(def.key)
        color = layer and layer.color or color
        title = Tr(Label(adapter, layer, handle))
        group = def and Tr(E.GROUP_TITLE[def.group]) or ""
        lines = def and Describe(adapter, owner, def) or {}
    else
        title, lines = Tr(texts.whole), { Tr(texts.help) }
        group = adapter.wholeGroup and adapter.wholeGroup(owner) or ""
    end
    P.SetTranslatedText(inspector.title, title)
    P.SetTranslatedText(inspector.group, group)
    inspector.swatch:SetColorTexture(color[1], color[2], color[3], 1)
    inspector.title:SetWidth(width - 16)
    inspector.facts:SetWidth(width)
    inspector.facts:SetText(table.concat(lines, "\n"))
    if #lines == 0 then return FACTS_TOP - 8 + GAP end
    return FACTS_TOP + math.ceil(inspector.facts:GetStringHeight() or 0) + GAP
end

-- The basics label and the scrolling area start `y` below the top.
local function PlaceBasics(inspector, y)
    inspector.basicsTitle:ClearAllPoints()
    inspector.clip:ClearAllPoints()
    inspector.basicsTitle:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD, -y)
    inspector.clip:SetPoint("TOPLEFT", inspector, "TOPLEFT", 1, -(y + LABEL))
    inspector.clip:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -1, FOOTER)
end

-- One panel per list of settings (BasicsPanel.lua); elements with the same
-- basics share it. The rows are the sections' own without their search
-- identity (BasicsView.Grid).
local function ShowBasics(adapter, owner, ctx, inspector, rules, signature, keyFn)
    Panel.Show(inspector, ctx, signature, function(panel, width)
        if adapter.render then return adapter.render(owner, panel, width, rules, inspector) end
        return (View.Grid(ctx, panel, adapter.page, adapter.id, rules, -2, width, inspector,
            { columns = 1, keyFn = keyFn }))
    end)
end

-- The "Open in all settings" button under the basics.
local function BuildFooter(adapter, host, inspector)
    local button = T.Button(inspector, "Open in all settings", 150, 22)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() adapter.openAll((adapter.bind(host)), inspector) end)
    button:SetPoint("BOTTOMLEFT", inspector, "BOTTOMLEFT", PAD, 8)
    button:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -PAD, 8)
    if M.AddTooltip then M.AddTooltip(button, "Open in all settings", ALL_HELP, { hook = true }) end
    inspector.allSettings = button
end

local function Build(adapter, host)
    local _, _, parent = adapter.bind(host)
    local inspector = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    host.inspector = inspector
    Panel.AttachHeading(inspector, PAD, FACTS_TOP)
    inspector.basicsTitle = T.Font(inspector, "GameFontDisableSmall", "", T.colors.muted)
    P.SetTranslatedText(inspector.basicsTitle, Tr("Basics"))
    inspector.basicsTitle:SetJustifyH("LEFT")
    Panel.Attach(inspector, Tr(adapter.texts.empty or EMPTY_HELP))
    BuildFooter(adapter, host, inspector)
    return inspector
end

local function Refresh(adapter, host)
    local inspector = host.inspector
    if not inspector or not inspector:IsShown() then return end
    local width = math.floor(inspector:GetWidth() or 0) - 2 * PAD
    if width < 40 then return end
    local owner, ctx = adapter.bind(host)
    local def, handle = adapter.elements.Current(owner)
    local y = PaintHeader(adapter, owner, inspector, width, def, handle)
    PlaceBasics(inspector, adapter.place and adapter.place(owner, inspector, y) or y)
    local rules, signature, keyFn = {}, "", nil
    if def or not handle then rules, signature, keyFn = adapter.rules(owner, def) end
    if #rules == 0 then signature = "" end
    inspector[adapter.rulesField or "rules"] = rules
    ShowBasics(adapter, owner, ctx, inspector, rules, signature, keyFn)
end

-- The page's Build, Refresh and RefreshCurrent for its adapter.
function Inspector.New(adapter)
    return {
        Build = function(host) return Build(adapter, host) end,
        Refresh = function(host) return Refresh(adapter, host) end,
        -- The shown panel's control values, after a page refresh or when it returns.
        RefreshCurrent = function(host) return Panel.RefreshCurrent(host.inspector) end,
    }
end
