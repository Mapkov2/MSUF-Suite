local _, P = ...
-- The Nameplates page's top bar (plan D7), right of the plate type tabs
-- (NameplatesWorkspace.Header, the shared Menu/EditorTopBar.lua header):
-- "Copy Enemy to…" and More (Compare plate types, Layout templates, the bar and castbar texture resets).
-- The page search is the field under "Parts" (Menu/ElementListSearch.lua).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PAGE = "suite_nameplates"
local TopBar = {}
P.NameplatesTopBar = TopBar
local GAP, EDGE = 8, 12
local COPY_LABEL, COPY_MIN_WIDTH, COPY_PADDING = "Copy %s to…", 120, 26
local KINDS = { "enemy", "neutral", "friendly", "friendlyNpc" }
local RESETS = { { "bars", "Reset nameplate bars" }, { "cast", "Reset nameplate castbar textures" } }

local function Workspace() return P.NameplatesWorkspace end

-- "Copy Enemy to…" keeps its widest translated caption whole.
local function TextWidth(text)
    local probe = TopBar.measure
    if not probe then
        probe = UIParent:CreateFontString(nil, "OVERLAY")
        probe:Hide()
        TopBar.measure = probe
    end
    if not (T.ApplyMenuFont and T.ApplyMenuFont(probe, nil, "card") ~= false and probe:GetFont()) then
        probe:SetFontObject("GameFontHighlightSmall")
    end
    probe:SetText(text)
    local measure = probe.GetUnboundedStringWidth or probe.GetStringWidth
    return math.ceil(measure(probe) or 0)
end

function TopBar.CopyCaption(kind) return Tr(COPY_LABEL):format(Tr(Workspace().Label(kind))) end

function TopBar.CopyWidth()
    local width = COPY_MIN_WIDTH
    for _, kind in ipairs(KINDS) do width = math.max(width, TextWidth(TopBar.CopyCaption(kind)) + COPY_PADDING) end
    return width
end

-- The two translated button captions and their gaps.
function TopBar.Room()
    local copy = TopBar.CopyWidth()
    return EDGE + math.max(42, TextWidth(Tr("More")) + COPY_PADDING) + GAP + copy + GAP, copy
end

function TopBar.RefreshCopy(ui)
    if ui.copy then P.SetButtonText(ui.copy, TopBar.CopyCaption(Workspace().Kind())) end
end

---------------------------------------------------------------- the ... menu
local function MoreMenu(ui, button, menu)
    local preview = ui.preview
    if preview then
        menu:CreateCheckbox(Tr("Compare plate types"), function() return preview.groupPreviewEnabled == true end,
            function() P.NameplatesMultiPreview.Set(preview, not preview.groupPreviewEnabled) end)
        local templates = menu:CreateButton(Tr("Layout templates"), function()
            P.NameplatesLayoutTemplates.Open(preview, button)
        end)
        if templates and templates.SetEnabled and not P.NameplatesLayoutTemplates.Available(preview) then
            templates:SetEnabled(false)
        end
    end
    -- The two resets MSUF's Bars and Castbar pages had for the Suite's rows (they ask first, one undo step).
    for _, reset in ipairs(RESETS) do
        menu:CreateButton(Tr(reset[2]), function() P.NameplateBarTextures.ConfirmReset(reset[1]) end)
    end
end

local function BuildMore(ui, head)
    local moreWidth = math.max(42, TextWidth(Tr("More")) + COPY_PADDING)
    local button = T.Button(head, "More", moreWidth, 24)
    HM.SkipHistoryCheckpoint(button)
    button:SetPoint("TOPRIGHT", head, "TOPRIGHT", -EDGE, -14)
    button:SetScript("OnClick", function(self)
        if P.Combat() then return end
        P.AnchoredContextMenu(self, function(_, menu) MoreMenu(ui, self, menu) end)
    end)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(button, P.Meta(PAGE, "nameplates", "view.more", "ephemeral"), "More", "button")
    end
    ui.more = button
    return button
end

local function BuildCopy(ui, head, width)
    -- Green like the ActionBars copy: it is the page's main action.
    local caption = TopBar.CopyCaption(Workspace().Kind())
    local copy = P.W.RoleButton and P.W.RoleButton(head, caption, "success", width, 24) or T.Button(head, caption, width, 24)
    local label = HM.GetControlLabel(copy)
    if label then label:SetWordWrap(false) end
    copy:SetPoint("TOPRIGHT", ui.more, "TOPLEFT", -GAP, 0)
    ui.copy = copy
    return copy
end

-- Builds the right side of the bar in `head` (the page's sticky header).
function TopBar.Build(_, head, ui)
    local _, copy = TopBar.Room()
    BuildMore(ui, head)
    BuildCopy(ui, head, copy)
end

-- Plate type tabs carry a dot while a type differs from its Look. No check
-- for that exists yet (a look switches to Custom on the first edit), so the
-- dot waits for TopBar.Differs(kind) from another package.
function TopBar.PaintDots(ui)
    local differs, buttons = TopBar.Differs, ui.selector and ui.selector.buttons
    if type(differs) ~= "function" or type(buttons) ~= "table" then return end
    for index, kind in ipairs(KINDS) do
        local button = buttons[index]
        if button then
            if not button.kindDot then
                button.kindDot = button:CreateTexture(nil, "OVERLAY")
                button.kindDot:SetSize(5, 5)
                button.kindDot:SetPoint("TOPRIGHT", button, "TOPRIGHT", -4, -4)
                local accent = T.colors.accent or T.colors.text
                button.kindDot:SetColorTexture(accent[1], accent[2], accent[3], 1)
            end
            button.kindDot:SetShown(differs(kind) == true)
        end
    end
end
