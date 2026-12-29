local root = assert(arg[1], "Suite root required")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Row(window, name)
    for _, row in ipairs(window.existing.rows) do
        if row:IsShown() and row.profileName == name then return row end
    end
    error("missing profile row: " .. name)
end

for _, forever in ipairs({ false, true }) do
    MapkoSkin = nil
    local skin = H.FakeSkin({ Default = { enabled = true }, Raid = { enabled = true, saved = "skin" } }, "Default")
    local suite = H.Setup({ root = root, forever = forever, addons = { MSUF_Suite_Skin = true } })
    local character = "Player-Choice"
    UnitGUID = function() return character end
    local DB, P, I = suite.Database, suite.SuiteProfiles, suite.Installer
    local receipt = { status = "complete", profile = "classic", frameProfileName = "Default" }
    suite.RootDB.installation = receipt
    suite.RootDB.characterInstallations = { ["Player-Other"] = "complete" }
    local function Add(name)
        MSUF_GlobalDB.profiles[name] = { general = {}, saved = name }
        suite.RootDB.profiles[name] = suite.CopyValue(suite.RootDB.profiles.Default)
        suite.RootDB.profiles[name].suite.modules.chat.enabled = false
    end
    Add("Raid")
    for index = 1, 12 do Add(("Profile %02d"):format(index)) end
    MSUF_GlobalDB.profiles["Frames only"] = { general = {} }
    suite.RootDB.profiles["Suite only"] = suite.CopyValue(suite.RootDB.profiles.Default)
    local preference, writes = "Raid", 0
    MSUF_GetDefaultProfileForNewCharacters = function() return preference end
    MSUF_SetDefaultProfileForNewCharacters = function(name)
        preference, writes = name, writes + 1
        return true
    end
    Check(P.NewCharacterDefault() == nil and I.IsFirstRunPending(), "unapplied default suppressed setup")
    Check(MSUF_SwitchProfile("Raid"), "fixture cannot activate existing profile")
    Check(P.NewCharacterDefault() == "Raid" and not I.IsFirstRunPending(), "applied explicit default not recognized")
    Check(not I.MaybeShow("login") and DB.GetCharacterInstallationStatus() == "complete", "explicit default did not finish setup")
    Check(writes == 0 and suite.RootDB.installation == receipt, "explicit default changed account metadata")
    character = "Player-Unknown"
    local modules = suite.RootDB.profiles.Raid
    suite.RootDB.profiles.Raid = nil
    Check(P.NewCharacterDefault() == nil and I.IsFirstRunPending(), "missing Suite twin suppressed setup")
    suite.RootDB.profiles.Raid = modules
    local frames = MSUF_GlobalDB.profiles.Raid
    MSUF_GlobalDB.profiles.Raid = nil
    Check(P.NewCharacterDefault() == nil and I.IsFirstRunPending(), "missing frame profile suppressed setup")
    MSUF_GlobalDB.profiles.Raid = frames
    receipt.newCharacterProfileOwned, receipt.frameProfileName = true, "Raid"
    Check(P.NewCharacterDefault() == nil and I.IsFirstRunPending(), "old automatic Suite default counted as consent")
    Check(P.EnsureNewCharacterProfile() and preference == nil, "old automatic default was not retired")
    Check(I.Open(), "manual installer did not open")
    local window = MSUFSuiteInstallFrame
    Check(window.ways[1]:IsShown() and not window.existing.page:IsShown(), "first page opened inside the profile list")
    H.Way(window, "existing")
    Check(window.existing.page:IsShown() and window.existing.scroll:GetVerticalScrollRange() > 0,
        "existing profile list does not scroll")
    for _, tile in ipairs(window.ways) do Check(not tile:IsShown(), "picker overlaps the ways") end
    Check(window.next:IsShown() and not window.next:IsEnabled(), "an empty choice can be confirmed")
    for _, row in ipairs(window.existing.rows) do
        Check(row.profileName ~= "Frames only" and row.profileName ~= "Suite only", "picker offered an incomplete profile")
        Check(row.caption:GetText() == row.profileName, "profile row label lost its name")
        Check(row.state:IsShown() == (row.profileName == "Raid"), "the list does not name the profile in use")
    end
    local row = Row(window, "Raid")
    Check(MSUF_SwitchProfile("Default"), "fixture cannot restore starting profile")
    local beforeDefault, beforeRaid = suite.RootDB.profiles.Default, suite.RootDB.profiles.Raid
    local function Pending(message)
        Check(DB.GetCharacterInstallationStatus() == nil and I.IsFirstRunPending(), message)
        Check(MSUF_ActiveProfile == "Default" and DB.GetActiveProfileName() == "Default", "failed selection changed active profile")
        Check(suite.RootDB.installation == receipt, "selection changed account receipt")
    end
    -- Raid was last used with a release that did not know this setting yet.
    local texts = beforeRaid.suite.modules.dataTexts
    texts.separatorLength, texts.bar1Enabled, beforeRaid.suite.revision = nil, true, beforeRaid.suite.revision - 1
    row.scripts.OnClick(row)
    Pending("looking at a profile already used it")
    Check(window.existing.chosen == "Raid" and window.next:IsEnabled()
        and window.next.caption:GetText() == suite.Text("Use this profile"), "a chosen profile cannot be used")
    local shown = window.layoutPreview.source
    Check(window.layoutPreview:IsShown() and shown.frames == frames and shown.profile.suite.modules.chat.enabled == false
        and shown.profile.suite.modules.dataTexts.bar1Enabled, "the preview does not show the chosen profile")
    Check(suite.DataTextEffectiveStyle(shown.profile.suite.modules.dataTexts, 1).separatorLength
        == suite.SuiteCatalog.dataTexts.rules.separatorLength.default, "the preview draws an older profile without its new settings")
    Check(texts.separatorLength == nil and beforeRaid.suite.revision < suite.Suite.MigrationRevision, "looking at a profile changed it")
    I.Refresh()
    Check(window.layoutPreview.source.profile == shown.profile, "a repaint reads the chosen profile again")
    local function Refused(message)
        window.next.scripts.OnClick(window.next)
        Pending(message)
        Check(window.status:GetText() ~= "" and window.existing.page:IsShown(), message .. ", without a reason")
    end
    H.combat = true
    Refused("combat selection completed setup")
    H.combat = false
    character = nil
    Refused("unknown identity completed setup")
    character = "Player-Unknown"
    MSUF_GlobalDB.profiles.Raid = nil
    Refused("deleted profile completed setup")
    MSUF_GlobalDB.profiles.Raid = frames
    local switch = MSUF_SwitchProfile
    MSUF_SwitchProfile = function() return false, "refused" end
    Refused("rejected profile switch completed setup")
    MSUF_SwitchProfile = switch
    window.next.scripts.OnClick(window.next)
    Check(DB.GetCharacterInstallationStatus() == "complete" and not I.IsFirstRunPending(), "successful retry did not finish setup")
    Check(MSUF_ActiveProfile == "Raid" and DB.GetActiveProfileName() == "Raid"
        and skin.Database.GetActiveProfileName() == "Raid", "reuse did not activate all profile owners")
    Check(suite.RootDB.profiles.Default == beforeDefault and suite.RootDB.profiles.Raid == beforeRaid
        and beforeRaid.suite.modules.chat.enabled == false, "reuse installed factory settings")
    Check(suite.RootDB.installation == receipt and suite.RootDB.characterInstallations["Player-Other"] == "complete",
        "reuse changed another character or account receipt")
    Check(#H.appliedScales == 0 and preference == nil and writes == 1, "reuse applied installer scaling or changed global default")
    Check(window.done[1]:IsVisible() and window.next.caption:GetText() == suite.Text("Reload UI")
        and not window.existing.page:IsShown(), "reuse did not show completion")
    window:Hide()
    local function AtStart(message)
        Check(window.startView == "ways" and window.existing.chosen == nil, message)
    end
    AtStart("closing kept the used profile chosen")
    SlashCmdList.MSUFSUITEINSTALL("")
    Check(I.IsOpen() and window.ways[1]:IsShown() and not window.existing.page:IsShown(), "manual reopen retained old picker")
    H.Way(window, "existing")
    Row(window, "Raid").scripts.OnClick(Row(window, "Raid"))
    window.back.scripts.OnClick()
    Check(window.ways[1]:IsShown() and not window.existing.page:IsShown() and not window.layoutPreview:IsShown(),
        "Back does not return to the ways")
    H.Way(window, "existing")
    window:Hide()
    AtStart("parent hide retained picker state")
    MSUF_GlobalDB.profiles.Raid = nil
    suite.RootDB.profiles.Raid = nil
    Add("Renamed")
    I.Open()
    H.Way(window, "existing")
    Check(Row(window, "Renamed") ~= nil, "reopened picker did not rescan profiles")
    for _, candidate in ipairs(window.existing.rows) do
        Check(not candidate:IsShown() or candidate.profileName ~= "Raid", "deleted profile remained selectable")
    end
    Check(#H.reported == 0, "profile choice raised: " .. tostring(H.reported[1]))
end
print("Suite installer profile choice: " .. checks .. " checks passed")
