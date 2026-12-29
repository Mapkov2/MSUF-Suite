local _, P = ...
local NS, S = P.NS, P.Suite
local MM = P.Minimap
local M = MM.M
-- The middle-click flyout of the Suite's micro menu (S.MicroMenuEntries in
-- MSUF_Suite_Modules/MicroMenu.lua: the offered buttons, their order and
-- labels; the game menu button is not offered here). A Blizzard panel opened
-- from an addon's click runs tainted and can later block talent changes or
-- group finder sign-ups, so the flyout holds secure "click" buttons: a row's
-- hardware click makes SecureActionButton_OnClick click the Blizzard micro
-- button from secure code. The flyout opens only out of combat and closes on
-- a choice, a click elsewhere, the combat start (PLAYER_REGEN_DISABLED comes
-- before the lockdown) and when the minimap stops.
local ROW, WIDTH, PAD, FONT = 20, 190, 6, 12
-- The quick bar icon (Shortcuts.lua) that opens the flyout of an action, besides the map's own buttons.
MM.flyoutCells = {}
local MICRO_MENU = NS.MinimapMiddleClick.MICRO_MENU
local flyout, openAction
local rows, entries = {}, {}

-- The flyout carries secure rows, so it is protected: it moves, shows and
-- hides out of combat only.
local function Close()
    if not flyout or not flyout:IsShown() or NS.IsCombatLocked() then return end
    flyout:Hide()
    MM.Unlisten("PLAYER_REGEN_DISABLED", "micro")
end
MM.CloseMicroMenu = Close

-- A press that would open the flyout again keeps it: its release closes it (Open).
local function ClickAway(_, _, button)
    local over = flyout:IsMouseOver()
    if S.Public(over) and over then return end
    if MM.MapPressRuns(button, openAction) then return end
    if button == "LeftButton" and MM.Focused(MM.flyoutCells[openAction]) then return end
    Close()
end

local function Row(index)
    local row = rows[index]
    if row then return row end
    row = S.CreateFrame("Button", nil, flyout, "SecureActionButtonTemplate")
    row:SetSize(WIDTH - PAD * 2, ROW)
    row:SetPoint("TOPLEFT", flyout, "TOPLEFT", PAD, -(PAD + ROW * index))
    row:SetAttribute("type", "click")
    -- SecureActionButton_OnClick acts on the press while ActionButtonUseKeyDown
    -- is on; the rows register the release, which must be the click.
    row:SetAttribute("useOnKeyDown", false)
    row:RegisterForClicks("LeftButtonUp")
    -- PostClick runs after the secure OnClick has clicked the micro button.
    row:SetScript("PostClick", Close)
    local highlight = S.CreateTexture(row, nil, "HIGHLIGHT")
    highlight:SetAllPoints(row)
    highlight:SetColorTexture(1, 1, 1, .12)
    row.label = S.CreateFontString(row, nil, "OVERLAY")
    row.label:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.label:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.label:SetJustifyH("LEFT")
    rows[index] = row
    return row
end

local function Build()
    if flyout then return end
    flyout = S.CreateFrame("Frame", nil, UIParent)
    flyout:SetFrameStrata("DIALOG")
    flyout:SetClampedToScreen(true)
    flyout:EnableMouse(true)
    flyout.back = S.CreateTexture(flyout, nil, "BACKGROUND")
    flyout.back:SetAllPoints(flyout)
    flyout.back:SetColorTexture(.05, .05, .05, .92)
    flyout.edges = {}
    for i = 1, 4 do flyout.edges[i] = S.CreateTexture(flyout, nil, "BORDER") end
    flyout.title = S.CreateFontString(flyout, nil, "OVERLAY")
    flyout.title:SetPoint("TOPLEFT", flyout, "TOPLEFT", PAD + 6, -PAD - 4)
    flyout:Hide()
    -- Both also run when the whole UI hides and returns around an open flyout.
    flyout:SetScript("OnShow", function() MM.Listen("GLOBAL_MOUSE_DOWN", "micro", ClickAway) end)
    flyout:SetScript("OnHide", function() MM.Unlisten("GLOBAL_MOUSE_DOWN", "micro") end)
    MM.microMenu = flyout
end

-- One row per entry (S.MicroMenuEntries' shape) of the first count entries.
local function Fill(count, title)
    local font = S.GlobalFontPath()
    for i = 1, count do
        local entry, row = entries[i], Row(i)
        row:SetAttribute("clickbutton", entry.button)
        row:SetEnabled(entry.enabled)
        S.SetFont(row.label, font, FONT, "")
        row.label:SetText(entry.label)
        local shade = entry.enabled and 1 or .5
        row.label:SetTextColor(shade, shade, shade)
        row:Show()
    end
    for i = count + 1, #rows do
        rows[i]:Hide()
        rows[i]:SetAttribute("clickbutton", nil)
    end
    S.SetFont(flyout.title, font, FONT, "")
    flyout.title:SetText(title)
    flyout.title:SetTextColor(.8, .8, .8)
    return count
end

-- Opens the flyout at the cursor with the entries collect(entries) fills (it
-- returns their count); a second click for the same action closes it.
local function Open(collect, title, action)
    if not M.active or NS.IsCombatLocked() then return end
    Build()
    if flyout:IsShown() then
        Close()
        return
    end
    local count = Fill(collect(entries), title)
    if count == 0 then return end
    openAction = action
    flyout:SetSize(WIDTH, PAD * 2 + ROW * (count + 1))
    MM.PaintPanel(flyout, MM.BorderRGB())
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    flyout:ClearAllPoints()
    flyout:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    flyout:Show()
    -- Until Close, not OnHide: a fight can start while the UI is hidden, and the lockdown then keeps the flyout up.
    MM.Listen("PLAYER_REGEN_DISABLED", "micro", Close)
end

local function MicroEntries(list) return S.MicroMenuEntries(list, false) end
function MM.OpenMicroMenu()
    Open(MicroEntries, S.Text("Micro menu"), MICRO_MENU)
end

-- Under WoW Forever's Gamepad UI (S.GamepadUI) the middle-click's calendar
-- and world map (Input.lua) and the quick bar's windows open through the same
-- flyout: one secure row that clicks Blizzard's own button (S.PanelButton),
-- because the map's OnMouseUp runs the Suite's code and cannot click securely.
-- action names the flyout: a press that would open it again finds it by that.
function MM.OpenWindowFlyout(panel, label, action)
    Open(function(list)
        local button = S.PanelButton(panel)
        if not button then return 0 end
        local entry = list[1] or {}
        list[1] = entry
        entry.button, entry.action, entry.label, entry.enabled = button, nil, label, true
        return 1
    end, label, action)
end
