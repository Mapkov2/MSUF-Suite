local _, Suite = ...
-- A one-time window for players who update an installed Suite: the rebuilt
-- nameplate menu, with a button that opens it. Once per account, after any
-- first-run setup, never in combat. A fresh install never sees it: setup
-- already shows the new menu. "Later" (or Escape) asks again at the next login.
local Notice = {}
Suite.UpdateNotice = Notice
local KEY = "nameplateMenu"
local DONE = "done"
local NOTICE_DELAY = 4
local FRAME_LEVEL = 500
local FRAME_NAME = "MSUFSuiteUpdateNotice"
local DISCORD = "https://discord.gg/2Gf9b2Wprz"
local A = Suite.InstallerAppearance
local frame, scheduled, shownThisSession, combatRetry

local function Text(english) return Suite.Text(english) end

local function Notices()
    local root = Suite.RootDB
    root.notices = root.notices or {}
    return root.notices
end

local function Answer(done)
    if done then Notices()[KEY] = DONE end
    if frame then frame:Hide() end
end

local function CreateNotice()
    local window = CreateFrame("Frame", FRAME_NAME, _G.UIParent, "BackdropTemplate")
    window:SetSize(460, 304)
    window:SetPoint("CENTER", 0, 80)
    window:SetFrameStrata("DIALOG")
    window:SetFrameLevel(FRAME_LEVEL)
    A.Shell(window)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", function(self) self:StartMoving() end)
    window:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    local brand = A.Label(window, "GameFontNormalSmall", 28, -18, 404, 17)
    brand:SetText("MSUF SUITE  /  " .. Text("WHAT'S NEW"))
    local title = A.Label(window, "GameFontNormalLarge", 28, -42, 404, 28)
    title:SetText(Text("The new nameplate menu"))
    local body = A.Label(window, "GameFontHighlight", 28, -78, 404, 100)
    body:SetText(Text("The nameplate menu was rebuilt.") .. " "
        .. Text("Pick a part in the preview or in the element list, and its most important settings show right next to it.")
        .. " " .. Text("Every other setting is one click away.") .. "\n\n"
        .. Text("Please try it and tell me what you think on Discord:"))
    -- WoW cannot open links: the invite sits in a read-only box, selected to copy.
    local box = A.Panel(window, 28, 96, 404, 28)
    local link = CreateFrame("EditBox", nil, box)
    link:SetPoint("TOPLEFT", box, "TOPLEFT", 10, 0)
    link:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -10, 0)
    link:SetFontObject("GameFontHighlight")
    link:SetAutoFocus(false)
    link:SetText(DISCORD)
    link:SetCursorPosition(0)
    link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    link:SetScript("OnMouseUp", function(self)
        self:SetFocus()
        self:HighlightText()
    end)
    link:SetScript("OnTextChanged", function(self, typed)
        if not typed then return end
        self:SetText(DISCORD)
        self:HighlightText()
    end)
    link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    link:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    window.discord = link
    local hint = A.Label(window, "GameFontDisableSmall", 28, -214, 404, 16)
    hint:SetText(Text("Click the link, then press Ctrl+C to copy it."))
    A.Button(window, 28, 20, 190, Text("Open the nameplate menu"), function()
        Answer(true)
        Suite.Menu.Open("suite_nameplates")
    end, true)
    A.Button(window, 226, 20, 100, Text("Later"), function() Answer(false) end)
    A.Button(window, 334, 20, 98, Text("No thanks"), function() Answer(true) end)
    -- Escape closes it like "Later".
    UISpecialFrames[#UISpecialFrames + 1] = FRAME_NAME
    Suite.Client.AttachControllerWindow(window)
    window:Hide()
    return window
end

-- Whether this account still owes the notice; a fresh install settles it.
function Notice.Pending()
    if not Suite.RootDB or not Suite.Client.isMainline or Notices()[KEY] == DONE then return false end
    if Suite.freshInstall then
        Notices()[KEY] = DONE
        return false
    end
    return true
end

local function WaitForCombatEnd()
    if not combatRetry then
        combatRetry = CreateFrame("Frame")
        combatRetry:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            Notice.MaybeShow()
        end)
    end
    combatRetry:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function Show()
    scheduled = false
    if shownThisSession or not Notice.Pending() or Suite.startupError or Suite.Installer.IsFirstRunPending()
        or Suite.Installer.IsOpen() or Suite.HostBridge.FirstRunPending() then return false end
    if Suite.InCombat() then
        WaitForCombatEnd()
        return false
    end
    frame = frame or CreateNotice()
    frame:Show()
    shownThisSession = true
    return true
end

-- After startup (Startup.ShowInstaller): a few seconds later, so the login's
-- own windows settle first.
function Notice.MaybeShow()
    if scheduled or shownThisSession or not Notice.Pending() then return end
    scheduled = true
    C_Timer.After(NOTICE_DELAY, function() Suite.Dispatch(Show) end)
end

Notice.Show, Notice.KEY = Show, KEY
