local _, Suite = ...
-- The suite's pages live in the load-on-demand MSUF_Suite_Options addon. It is
-- loaded right after MSUF's own options addon (Main and Classic builds use the
-- same name and the same public Menu2 table), so no MSUF file carries suite code.
local Menu = {}
Suite.Menu = Menu
local HOST_OPTIONS = "MidnightSimpleUnitFrames_Options"
local SUITE_OPTIONS = "MSUF_Suite_Options"
local watcher
-- MSUF preloads its options during the first world entry; Startup ends this window one frame later (EndLogin).
local loginWindow = true

local function LoadAddOnByName(name)
    local loaded, reason = C_AddOns.LoadAddOn(name)
    return Suite.Client.IsAddOnLoaded(name) or loaded == true, reason
end

-- Registers the suite pages once MSUF's Menu2 exists. Returns true when the
-- pages are (or already were) registered. quiet: MSUF loads its options at
-- login, so the automatic attach keeps the chat clean; a real open still says
-- why the suite pages are missing.
function Menu.Attach(quiet)
    if Menu.attached then return true end
    if not Suite.Client.IsAddOnLoaded(HOST_OPTIONS) then return false end
    if not Suite.Client.IsAddOnLoaded(SUITE_OPTIONS) then
        local ok, reason = LoadAddOnByName(SUITE_OPTIONS)
        if not ok then
            Menu.error = Suite.Client.LoadReasonText(reason, Suite.Text("not loaded"))
            if not quiet then
                Suite.Print(Suite.Text("Cannot load %s: %s"):format("MSUF Suite - Options", Menu.error))
            end
            return false
        end
    end
    -- MSUF_Suite_Options sets Menu.attached when its registration completed.
    return Menu.attached == true
end

-- MSUF may have loaded its options before Suite startup, or load them while we are watching.
local function AttachHost()
    if not Menu.Attach(true) then return false end
    if loginWindow and not Suite.InCombat() then Menu.EditorNamespace.PreloadEditors() end
    return true
end

local function OnEvent(frame, _, name)
    if name ~= HOST_OPTIONS then return end
    frame:UnregisterEvent("ADDON_LOADED")
    AttachHost()
end

-- Called from startup. Allocates the watcher only while MSUF's options are
-- still unloaded; it unregisters itself on the first matching ADDON_LOADED.
function Menu.Watch()
    if AttachHost() or watcher then return end
    watcher = CreateFrame("Frame")
    watcher:SetScript("OnEvent", OnEvent)
    watcher:RegisterEvent("ADDON_LOADED")
end

function Menu.EndLogin()
    loginWindow = false
end

-- Opens a suite page through MSUF's public menu entry point. MSUF's facade
-- loads its options addon on demand, which in turn attaches the suite pages.
-- Without a page it opens the MSUF dashboard.
function Menu.Open(page, moduleID)
    if Suite.IsCombatLocked() then return false end
    local open = _G.MSUF2_Open
    if type(open) ~= "function" then return false end
    if Suite.Client.IsAddOnLoaded(HOST_OPTIONS) and not Menu.Attach() then return false end
    if open(page or "home") == false then return false end
    if page and page:match("^suite_") and not Menu.Attach() then return false end
    -- The facade has now loaded and built the destination. QoL feature details
    -- live behind category accordions and tabs, including on cached pages.
    if page == "suite_qualityOfLife" and moduleID then
        if not Menu.Attach() or not Menu.FocusQualityOfLifeModule then return false end
        return Menu.FocusQualityOfLifeModule(moduleID)
    end
    if moduleID then return Menu.Attach() and Menu.FocusOwnedTool(moduleID) end
    return true
end

-- Menu.Open attaches Suite Options, which registers these focus handlers even before editor content loads.
function Menu.OpenActionBar(index)
    if Suite.InCombat() or not Menu.Open("suite_actionbars") then return false end
    return Menu.FocusActionBar(index) == true
end

function Menu.OpenMeterWindow(index)
    if Suite.InCombat() or not Menu.Open("suite_damageMeter") then return false end
    return Menu.FocusMeterWindow(index) == true
end

function Menu.OpenCooldownBar(slot)
    if Suite.InCombat() or not Menu.Open("suite_cooldownManager") then return false end
    return Menu.FocusCooldownBar and Menu.FocusCooldownBar(slot) == true or false
end

-- /msuite help: one line per Suite command, long form first, from one list. A module's command shows while it is
-- registered (its module runs). The short aliases /keys and /way are left out: another addon can own them.
function Menu.PrintHelp()
    local list = {
        { "MSUFSUITE", "/msuite", "Open MSUF" },
        { "MSUFSUITEINSTALL", "/msuite setup (/msufsuite)", "Suite Setup" },
        { "MSUFSUITEQUICKACTIONS", "/msufactions", "Quick actions" },
        { "MSUFLOOT", "/msufloot settings | test | last", "Loot roll window" },
        { "MSUFPLANNER", "/msufplan (/plan)", "Adventure Planner" },
        { "MSUFSUITERAID", "/msufraid", "Raid shortcuts" },
        { "MSUFSUITEPULL", "/msufpull 1-60", "Pull timer" },
        { "MSUFSUITEMARK", "/msufmark tank | healer", "Raid shortcuts" },
        { "MSUFSUITEGUILDPRIVACY", "/msufguildprivacy", "Guild chat privacy cover" },
        { "MSUFSUITEMANUALROLLS", "/msufrolls", "Manual rolls" },
        { "MSUFSUITEKEYS", "/msufkeys party | raid | instance | guild", "Keystone" },
        { "MSUFSUITENAV", "/msufnav x y | list | save | next | stop", "Navigation" },
        { "MSUFSUITEWAY", "/msufway x y", "Map waypoint" },
        { "MSUFSUITECOPYSPELL", "/msufcopyspell", "Copy spell ID" },
        { "MSUFSUITEDEVMODE", "/msufdev", "Dev Mode" },
    }
    Suite.Print(Suite.Text("Commands:"))
    for i = 1, #list do
        local entry = list[i]
        if SlashCmdList[entry[1]] then Suite.Print(entry[2] .. " – " .. Suite.Text(entry[3])) end
    end
end

-- /msuite opens MSUF, /msuite setup is /msufsuite, any other word lists the Suite commands.
function Menu.Command(message)
    local command = (Suite.PublicText(message) or ""):match("^%s*(.-)%s*$"):lower()
    if command == "" then
        -- A macro runs in a secure click with a small script budget: MSUF's own queue loads the cold menu a frame later.
        local queue = SlashCmdList.MSUF2OPTIONS
        if queue and not Suite.IsCombatLocked() and not Suite.Client.IsAddOnLoaded(HOST_OPTIONS) then return queue("home") end
        return Suite.Suite.Open()
    end
    if command == "setup" then return SlashCmdList.MSUFSUITEINSTALL("") end
    Menu.PrintHelp()
end

SLASH_MSUFLOOT1 = "/msufloot"
SlashCmdList.MSUFLOOT = function(message)
    local command = (Suite.PublicText(message) or ""):match("^%s*(.-)%s*$"):lower()
    if command == "settings" then return Suite.OpenLootRollSettings() end
    local module = Suite.Suite.instances.lootRolls
    if not module or not module.active then
        Suite.Print(Suite.Text("Enable the Suite loot roll window first."))
        return
    end
    if command == "test" or command == "test 40" then
        module:Preview(40)
    elseif command == "test 5" then
        module:Preview(5)
    else
        module:ToggleRollHistory(command == "last")
    end
end

-- A summary for MSUF's dashboard card. Pure reads (safe in combat); the
-- returned table is a new one and the only allocation. nil while the Suite
-- has not started (a startup error, or a login in combat not yet finished).
-- needsSetup: setup is pending for the active character and profile.
local displayVersion
function Suite.GetOverview()
    local S = Suite.Suite
    if Suite.startupError or not S.started or type(Suite.RootDB) ~= "table" then return nil end
    if displayVersion == nil then
        local version = C_AddOns.GetAddOnMetadata("MSUF_Suite", "Version")
        displayVersion = type(version) == "string" and version or ""
    end
    -- Match InstallerModules: count only real modules available on this client.
    local order, enabled, total = S.order, 0, 0
    for i = 1, #order do
        local spec = S.catalog[order[i]]
        if not (spec and (spec.settingsOnly or spec.available and not spec.available())) then
            total = total + 1
            if S.Config(order[i]).enabled == true then enabled = enabled + 1 end
        end
    end
    local installation = Suite.Database.GetCharacterInstallationStatus()
    return {
        version = displayVersion,
        total = total,
        enabled = enabled,
        needsSetup = installation ~= "complete" and installation ~= "skipped" and not Suite.SuiteProfiles.NewCharacterDefault(),
    }
end
