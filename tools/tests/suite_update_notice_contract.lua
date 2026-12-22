-- The one-time "new nameplate menu" window for players who update an
-- installed Suite (Core/UpdateNotice.lua) on the real core through the
-- installer: a fresh install never sees it, an update sees it once per
-- account, "Later" asks again at the next login only, combat, first-run setup
-- and host onboarding hold it back, and its button opens the nameplate page.
local root = assert(arg[1], "Suite root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local suite = H.Setup({ root = root })
C_Timer = { After = function(_, callback) callback() end }
local buttons, opened = {}, {}
local Button = suite.InstallerAppearance.Button
suite.InstallerAppearance.Button = function(parent, x, y, width, caption, callback, primary)
    buttons[caption] = callback
    return Button(parent, x, y, width, caption, callback, primary)
end
-- The harness stops at Core/Installer.lua; Core/Menu.lua loads later.
suite.Menu = { Open = function(page)
    opened[#opened + 1] = page
    return true
end }

local function Login()
    MSUFSuiteUpdateNotice = nil
    buttons = {}
    assert(loadfile(root .. "/MSUF_Suite/Core/UpdateNotice.lua"))("MSUF_Suite", suite)
    return suite.UpdateNotice
end
local function Shown() return MSUFSuiteUpdateNotice ~= nil and MSUFSuiteUpdateNotice:IsShown() end

-- A fresh install settles the notice: setup already shows the new menu.
suite.freshInstall = true
local notice = Login()
notice.MaybeShow()
assert(not Shown() and suite.RootDB.notices.nameplateMenu == "done", "a fresh install was asked to try the new menu")

-- An update, while the character's first-run setup is still open: not yet.
suite.freshInstall, suite.RootDB.notices = false, nil
notice = Login()
notice.MaybeShow()
assert(not Shown() and notice.Pending(), "the notice interrupted first-run setup")

suite.Database.SetCharacterInstallationStatus("complete")
H.combat = true
notice = Login()
notice.MaybeShow()
assert(not Shown(), "the notice opened in combat")
H.combat = false

notice = Login()
notice.MaybeShow()
assert(Shown(), "an updated Suite did not ask to try the new nameplate menu")
local special = false
for _, name in ipairs(UISpecialFrames) do special = special or name == "MSUFSuiteUpdateNotice" end
assert(special, "Escape does not close the notice")
assert(MSUFSuiteUpdateNotice.discord:GetText() == "https://discord.gg/2Gf9b2Wprz", "the notice lost the Discord invite")

-- "Later": closed, asked again at the next login, never twice in a session.
assert(buttons.Later, "the notice has no Later button")
buttons.Later()
assert(not Shown() and notice.Pending(), "Later settled the notice")
notice.MaybeShow()
assert(not Shown(), "the notice came back in the same session")
notice = Login()
notice.MaybeShow()
assert(Shown(), "Later did not ask again at the next login")

-- Clicking the main button during combat or a refused open hides the window
-- without consuming the one-time notice.
H.combat = true
buttons["Open the nameplate menu"]()
assert(not Shown() and notice.Pending() and #opened == 0,
    "clicking the button during combat settled the notice or opened the menu")
H.combat = false
notice = Login()
notice.MaybeShow()
local allowOpen = false
local realOpen = suite.Menu.Open
suite.Menu.Open = function(page)
    if not allowOpen then return false end
    return realOpen(page)
end
buttons["Open the nameplate menu"]()
assert(not Shown() and notice.Pending() and #opened == 0,
    "a refused Menu.Open settled the notice")
allowOpen = true
suite.Menu.Open = realOpen
notice = Login()
notice.MaybeShow()

-- The main button opens the nameplate page and settles the notice.
buttons["Open the nameplate menu"]()
assert(not Shown() and opened[1] == "suite_nameplates", "the button did not open the nameplate menu")
assert(suite.RootDB.notices.nameplateMenu == "done" and not notice.Pending(), "opening the menu did not settle the notice")
notice = Login()
notice.MaybeShow()
assert(not Shown(), "a settled notice came back")

-- "No thanks" settles it as well.
suite.RootDB.notices = nil
notice = Login()
notice.MaybeShow()
buttons["No thanks"]()
assert(not Shown() and not notice.Pending() and #opened == 1, "No thanks did not settle the notice quietly")
print("ok update notice: once per account, after setup, outside combat")
