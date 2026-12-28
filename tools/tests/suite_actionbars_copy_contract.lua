-- Exercises the real Copy To selection/write functions without constructing Menu2.
local root = assert(arg[1], "repository root required")
local file = assert(io.open(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBars.lua", "rb"))
local source = file:read("*a"); file:close()
-- The page's copy part: from the top of the file to the Copy To popup's chrome (BuildCopySummary).
local last = assert(source:find("local function BuildCopySummary", 1, true))
local config, rules, history, writes, confirmed, combat = {}, {}, 0, 0, 0, false
-- The page reads the Suite namespace's client facts (Core/Platform.lua) at load.
-- The catalog's choice values (Core/Catalog/ActionBars.lua), as the client's namespace has them.
local _, catalog = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "actionbars", "ActionBars")
local P = { Suite = { ActionBarCount = 4, ActionBarTitles = {"Action bar 1", "Action bar 2", "Action bar 3", "Action bar 4"},
        Client = { isForever = false }, ActionBarEnum = catalog.ActionBarEnum },
    S = {}, M = {}, W = {}, T = {}, Tr = function(x) return x end, catalog = { actionbars = { rules = {} } } }
-- The selected bar is the editor's scope (ActionBarsAdapter.lua); every bar exists here.
P.ActionBarsAdapter = { Bar = function() return 1 end, Available = function() return true end,
    BarOff = function() return false end }
-- The bar's tab name (ActionBarsRegistry.lua), the one name the page uses for a bar (UX12 E30).
P.ActionBarsScopeLabel = function(scope) return "Bar " .. scope:match("%d+") end
P.catalog.actionbars.rules = setmetatable(rules, { __index = function() return {} end })
P.Help = function(a) return a end
P.ActionBarsAdapter.AllBars = function() return false end
P.Get = function(_, key) return config[key] end
P.StepValue = function(_, _, value) return tostring(value) .. " px" end
P.Combat = function() return combat end
P.WithHistory = function(_, _, callback) history = history + 1; return callback() end
P.SetMany = function(_, values) writes = writes + 1; for k,v in pairs(values) do config[k] = v end; return true end
P.Refresh = function() end
-- Copy to All asks first through the pages' confirmation (Menu/Bridge.lua).
P.Confirm = function(_, _, onAccept) confirmed = confirmed + 1; onAccept() end
local code = source:sub(1, last-1) ..
    "return { targets=CopyDestination, click=SelectCopyDestination, run=RunCopyTo, scopes=copyScopes, value=SingleValue }"
local api = assert(loadstring(code))("Options", P)
for i=1,4 do config["bar"..i.."Size"]=30+i;config["bar"..i.."X"]=i*10 end
for k in pairs(api.scopes) do api.scopes[k] = k=="layout" end
local choices=api.targets(1)
assert(choices[2] and not choices[3])
api.click(2);api.click(3);api.click(4)
local hidden=0
local popup={Hide=function() hidden=hidden+1 end}
api.run(popup)
assert(config.bar2Size==32 and config.bar3Size==31 and config.bar4Size==31, "copy touched unselected target or missed subset")
assert(config.bar3X==30 and config.bar4X==40 and history==1 and writes==1 and confirmed==0, "subset lost positions or one-step undo")
api.click(3);api.click(4);api.run(popup)
assert(history==1 and hidden==1, "empty selection copied")
api.click("all");api.run(popup)
assert(config.bar2Size==31 and confirmed==1 and history==2, "All lost confirmation or target")
config.bar1Size, config.bar1Spacing, config.bar3Spacing = 47, 10, 4
api.click(2)
popup.singleField = "Size"
api.run(popup)
assert(config.bar2Size==31 and config.bar3Size==47 and config.bar4Size==47
    and config.bar3Spacing==4 and config.bar3X==30 and history==3 and writes==3, "single size leaked other settings")
api.run(popup)
assert(history==3, "identical sizes produced an undo entry")
config.bar2Size=37
api.run(popup,{from=true, source=2, target=1})
assert(config.bar1Size==37 and config.bar1Spacing==10 and config.bar1X==10 and history==4 and writes==4,
    "reverse copy must write just the selected field to the current bar")
combat=true;api.run(popup);assert(history==4, "copy ran in combat")
combat=false
config.bar1CooldownSize, config.bar2CooldownSize = 16, 16
config.bar1CooldownAutoSize, config.bar2CooldownAutoSize = true, false
assert(api.value(1, "CooldownSize") == "16 px · Auto" and api.value(2, "CooldownSize") == "16 px",
    "equal cooldown sizes conceal a change to automatic sizing")
assert(api.value(1, "Size") == "37 px", "automatic sizing leaked into button size")
popup.singleField = "CooldownSize"
api.run(popup, {from=true, source=2, target=1})
assert(not config.bar1CooldownAutoSize and api.value(1, "CooldownSize") == "16 px", "reverse copy lost automatic sizing")
print("Action bar copy: arbitrary subset, groups, positions, single history write, empty target, all confirmation and combat gate passed")
