-- Suite keys on the real MSUF menu: Bindings.xml hides every Suite command from the game's key binding page, so each
-- one must have its row under Miscellaneous, be found by the menu search and still show in the Action and key review.
-- With a host that has no such page (MSUF 7.0) the Suite loads and its buttons say so.
local root, flavor, host = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline", assert(arg[3]):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local P, menu = Support.MenuOptions(root, flavor, host)
local M, env, world, Suite = menu.M, menu.env, menu.world, menu.env.MSUFSuite
local bridge = Suite.HostBridge

local printed
Suite.Print = function(message) printed = message end
local core = env.MSUF_NS

-- The Action and key review lists a hidden command that has a key: GetBinding leaves it out.
local function CheckReview(command, key)
    local review
    local audit = { NS = { InCombat = function() return false end, HostBridge = bridge }, Suite = {
        PublicText = function(value) return type(value) == "string" and value or nil end,
        Public = function() return true end, Finish = function() end, Finite = function(value) return type(value) == "number" end,
        Text = function(text) return text end, Install = function(_, module) review = module end,
        ToolListWindow = { Refresh = function() end, Open = function() return true end },
    } }
    env.GetNumBindings = function() return 1 end
    env.GetBinding = function() return "JUMP", "MOVEMENT", "SPACE" end
    env.GetBindingKey = function(name) if name == command then return key end end
    env.GetBindingAction = function(name) return name == key and command or name == "SPACE" and "JUMP" or "" end
    env.C_KeyBindings = { GetBindingContextForAction = function() end }
    assert(world:LoadFile(root .. "/MSUF_Suite_QualityOfLife/KeyAudit.lua", "MSUF_Suite_QualityOfLife", audit))
    review.config = {}
    review:Open()
    local rows = {}
    for _, row in ipairs(review.rows) do rows[row.key] = row end
    assert(rows["binding:JUMP"] and rows["binding:" .. command], "the review lost the hidden Suite keys")
    assert(rows["binding:" .. command].detail:find(key, 1, true) == 1, "the review does not show the key")
end
if not core.AddKeyBindings then
    bridge.OpenKeyBindings(M, "suite")
    assert(printed == "Update MSUF to set this key.", "an older MSUF leaves the button without an answer")
    CheckReview("MSUFSUITE_TOGGLE_MAP_OVERLAY", "SHIFT-M")
    print("PASS suite key bindings: older host (" .. flavor .. ")")
    return
end

-- Every Suite command the player can bind is listed exactly once, under a name.
local file = assert(io.open(root .. "/MSUF_Suite/Bindings.xml", "rb"))
local xml, listed, total = file:read("*a"), {}, 0
file:close()
for _, group in ipairs(bridge.KeyBindingGroups()) do
    if group.id:find("^suite_keys_") then
        for _, command in ipairs(group.commands) do
            assert(not listed[command], command .. " is listed twice")
            listed[command], total = group, total + 1
            assert(M.KeyBindingLabel(command) ~= command, command .. " has no name")
        end
    end
end
for tag in xml:gmatch("<Binding%s[^>]*>") do
    local command = tag:match('name="([^"]+)"')
    if not command:find("^MSUFSUITE_CHARACTER_FROM_") then   -- delegates the Suite binds itself
        assert(listed[command], command .. " has no row under Miscellaneous")
        total = total - 1
    end
end
assert(total == 0, "a listed command is not in Bindings.xml")

-- The button of a Suite page opens the section, and its row sets the key.
local bound = { ["SHIFT-M"] = "MSUFSUITE_TOGGLE_MAP_OVERLAY" }
env.GetBindingKey = function(command, mode)
    if mode then return end
    for key, owner in pairs(bound) do if owner == command then return key end end
end
env.GetBindingAction = function(key) return bound[key] or "" end
env.SetBinding = function(key, command) bound[key] = command return true end
env.SaveBindings = function() end
env.GetCurrentBindingSet = function() return 1 end
env.GetBindingText = function(key) return key end
env.GetConvertedKeyOrButton = function(key) return key end
env.IsKeyPressIgnoredForBinding = function() return false end
env.CreateKeyChordStringUsingMetaKeyState = function(key) return key end
bridge.OpenKeyBindings(M, "suite")
menu:RunTimers(1000)
assert(M.activeKey == "opt_misc" and not printed, "the button did not open Miscellaneous")
local section = assert(M.cache.opt_misc.sections.suite_keys_suite, "Miscellaneous has no Suite section")
assert(section._msuf2CollapsibleEntry.open, "the Suite section stayed closed")
local controls = {}
for _, widget in ipairs(M.cache.opt_misc.searchWidgets) do
    local record = widget._msuf2RuntimeControlRecord
    if record then controls[record.controlId] = widget end
end
local overlay = assert(controls["menu2.opt.misc.global.key.binding.msufsuite.toggle.map.overlay"], "the map overlay has no row")
assert(overlay:GetText() == "SHIFT-M", "a key saved before the move is not shown: " .. tostring(overlay:GetText()))
overlay:Click("LeftButton")
overlay:GetScript("OnKeyDown")(overlay, "F7")
assert(bound.F7 == "MSUFSUITE_TOGGLE_MAP_OVERLAY" and not bound["SHIFT-M"], "the row did not set the key")

-- The search knows the rows without the page: one row per command, each leading to its section.
env.C_SpecializationInfo.GetSpecialization = function() return 1 end
env.C_SpecializationInfo.GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture" end
local api, ready, found = M.Search._CoreAPI, false, {}
api.GetSearchRecords()
assert(api.WhenIndexReady(function() ready = true end))
for _ = 1, 3000 do
    if ready then break end
    menu:RunTimers(1000)
end
assert(ready, "the search index did not complete")
for _, record in ipairs(api.GetSearchRecords()) do
    local section = record.key == "opt_misc" and record.sectionId
    if type(section) == "string" and section:find("^suite_keys_") then found[record.label] = section end
end
for command, group in pairs(listed) do
    local label = M.KeyBindingLabel(command)
    assert(found[label] == group.id, "the search does not know " .. label)
end

CheckReview("MSUFSUITE_TOGGLE_MAP_OVERLAY", "F7")
print("PASS suite key bindings (" .. flavor .. ")")
