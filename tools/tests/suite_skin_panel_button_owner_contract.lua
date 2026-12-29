-- UIPanelButton_OnShow reaches every button of a load-on-demand window on each
-- opening. The shared panel-button skin leaves a button alone while another
-- adapter owns it. Real Surface, ControlSkin, UIPanelButtons and MacroWindow.
local root = assert(arg[1], "Suite root required")
local file = assert(io.open(root .. "/tools/tests/suite_skin_motion_contract.lua", "rb"))
local fixture = file:read("*a")
file:close()
local finish = assert(fixture:find("local parent = Target(", 1, true))
local body = [=[
local function Ignored(target) return setmetatable(target or {}, { __index = function() return Noop end }) end
NS.CombatGate.RunOrDefer = function(_, callback) callback() return true end
NS.ContentMotion, NS.WindowMotion, NS.BlizzardYellow = Ignored(), Ignored(), Ignored(NS.BlizzardYellow)
NS.Checkmarks.buttonOwners, NS.Checkmarks.TrackTexture, NS.Checkmarks.UntrackOwner = {}, Noop, Noop
NS.WindowActionSkin.GetOwner = Noop
NS.Client.HasAddOn = function() return true end
NS.SuiteCore = function() return { Suite = {}, PublicText = Noop } end
NS.DB.enabled, EventUtil = true, { ContinueOnAddOnLoaded = Noop }
hooksecurefunc = function(target, name, callback)
    if callback == nil then target, name, callback = _G, target, name end
    local previous = assert(target[name])
    target[name] = function(...) previous(...) callback(...) end
end
UIPanelButton_OnShow, UIPanelCloseButton_SetBorderAtlas = Noop, Noop
Load("../MSUF_Suite/Appearance/Cosmetics.lua")
Load("Adapters/AdapterKit.lua")
Load("Adapters/AdapterTextColors.lua")
Load("Adapters/UIPanelButtons.lua")
Load("Adapters/MacroWindow.lua")
NS.UIPanelButtons.Apply()
NS.MacroWindow.Start("blizzardWindows")

-- Blizzard_MacroUI.xml: both buttons inherit UIPanelButtonTemplate and bind
-- the already hooked global. Children show before their window.
local function PanelButton(parent)
    local button = Target("Button", parent)
    button.Left, button.Middle, button.Right = Texture(), Texture(), Texture()
    return button
end
MacroFrame = Target("Frame", UIParent)
MacroFrame.shown, MacroFrame.Update, MacroFrame.SelectMacro = false, Noop, Noop
MacroSaveButton = PanelButton(MacroFrame)
local other = PanelButton(MacroFrame)
local function Open()
    MacroFrame.shown = true
    UIPanelButton_OnShow(MacroSaveButton)
    UIPanelButton_OnShow(other)
    MacroFrame:Fire("OnShow")
    MacroFrame.shown = false
end
local function ExpectSave(message)
    local spec = assert(NS.Registry.GetSurface(MacroSaveButton), "Save has no surface").spec
    assert(spec.role == "buttonPrimary" and NS.ControlSkin.GetOwner(MacroSaveButton) == "blizzardWindows", message)
end
NS.MacroWindow.Apply(MacroFrame, "blizzardWindows")
for opening = 1, 3 do
    Open()
    ExpectSave("opening " .. opening .. " painted Save as an ordinary button")
    assert(NS.ControlSkin.GetOwner(other) == "uipanel-buttons", "a button without another owner lost the shared skin")
end
-- A popup or icon button changed in combat refreshes every known button after it.
NS.UIPanelButtons.Refresh()
ExpectSave("the shared refresh took Save over from the macro window")
-- Without its other owner the button belongs to the shared skin again.
NS.ControlSkin.DisableOwner("blizzardWindows")
NS.UIPanelButtons.Refresh()
assert(NS.ControlSkin.GetOwner(MacroSaveButton) == "uipanel-buttons", "a released button stayed without a skin")
print("Skin panel button owner: openings, shared refresh and release passed (" .. (arg[2] or "?") .. ")")
]=]
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    arg[2] = flavor
    assert(loadstring(fixture:sub(1, finish - 1) .. body, "@panel_button_owner_fixture"))()
end
