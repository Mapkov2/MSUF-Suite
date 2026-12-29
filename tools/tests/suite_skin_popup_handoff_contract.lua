-- Static popups: while the Suite's popup module paints them it owns their
-- panels and text (Core/SuiteOwnership.lua; GenericWindowsCatalog leaves the
-- panels to it). It paints no button, so the skin keeps styling the popup
-- buttons and adopting the close button before, during and after the
-- module's look, as it did before the ownership surface existed. Real
-- UIPanelButtons.lua, SuiteOwnership.lua and Safety.lua.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then target, method, callback = _G, target, method end
    local original = target[method]
    assert(type(original) == "function", "hook target missing: " .. tostring(method))
    target[method] = function(...)
        original(...)
        callback(...)
    end
end
UIPanelButton_OnShow = Noop
UIPanelCloseButton_SetBorderAtlas = Noop
EventUtil = { ContinueOnAddOnLoaded = Noop }

local function Region()
    local region = { alpha = 1 }
    function region:IsForbidden() return false end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(alpha) self.alpha = alpha end
    function region:IsShown() return self.hidden ~= true end
    function region:Show() self.hidden = nil end
    function region:Hide() self.hidden = true end
    return region
end
local function PopupButton(name)
    local button = Region()
    button.name = name
    button.normal, button.Flash = Region(), Region()
    function button:IsProtected() return false, false end
    function button:GetNormalTexture() return self.normal end
    return button
end
local popupButtons = { PopupButton("StaticPopup1Button1"), PopupButton("StaticPopup1Button2") }
local popup = Region()
popup.CloseButton = PopupButton("StaticPopup1CloseButton")
popup.ButtonContainer = { Buttons = popupButtons }
function popup:IsProtected() return false, false end
function popup:GetName() return "StaticPopup1" end
function popup:SetupButtons() end
function popup:SetupCloseButton() end
StaticPopup1 = popup

local skinned, released, adopted, actionReleased = {}, {}, {}, {}
local owned, locked, utility = false, false, true
MSUFSuite = { Suite = { OwnsBlizzardSurface = function(surface)
    return surface == "staticPopups" and owned
end } }
local NS = {
    SuiteCore = function() return MSUFSuite end,
    DB = { enabled = true, skins = {} },
    IsCombatLocked = function() return locked end,
    GenericWindows = { IsCategoryEnabled = function(category) return category ~= "utility" or utility end },
    CombatGate = { RunOrDefer = Noop, Cancel = Noop },
    ControlSkin = {
        MarkFixedButtonSpec = function(spec) return spec end,
        ApplyButton = function(button) skinned[button] = (skinned[button] or 0) + 1; return {} end,
        ApplyUIPanelButton = function(button) skinned[button] = (skinned[button] or 0) + 1; return {} end,
        ApplyThreeSliceButton = function() return {} end,
        Disable = function(button) released[button] = true; return true end,
        DisableOwner = Noop,
        GetOwner = function() return nil end,
        IsWarm = Noop,
    },
    WindowActionSkin = {
        AdoptNativeVisual = function(button) adopted[button] = (adopted[button] or 0) + 1 end,
        SyncNativeVisual = function(button) adopted[button] = (adopted[button] or 0) + 1; return {} end,
        Disable = function(button) actionReleased[button] = true end,
        GetOwner = function() return nil end,
        IsApplied = function() return false end,
    },
    Checkmarks = { TrackTexture = Noop, UntrackOwner = Noop, IsRedButtonArtKit = function() return false end },
}
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "../MSUF_Suite/Appearance/Cosmetics.lua", "Core/SuiteOwnership.lua",
    "Adapters/UIPanelButtons.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end
local Buttons = NS.UIPanelButtons

-- Free popups: the skin styles their buttons and adopts the close button.
assert(Buttons.Apply())
Check((skinned[popupButtons[1]] or 0) > 0 and (skinned[popupButtons[2]] or 0) > 0,
    "the skin did not style free static popup buttons")
Check(popupButtons[1].normal.alpha == 0, "the native popup button art was not faded")
-- PulseAnim (button1Pulse: "no time left" resurrection) animates the glow's alpha from 0 to 1.
popupButtons[1].Flash:SetAlpha(1)
Check(not popupButtons[1].Flash:IsShown(), "Blizzard's glow pulsed over the skinned popup button")
popup:SetupCloseButton({ closeButton = true })
Check(adopted[popup.CloseButton] == 1, "the skin did not adopt a free popup close button")
local legacy = PopupButton("ContractLegacyButton")
UIPanelButton_OnShow(legacy)
Check(skinned[legacy] == 1, "a legacy UIPanelButton was not styled")

-- The popup module paints the popups: their buttons and close button keep
-- the skin, also when Blizzard sets a popup up again.
owned = true
Buttons.Refresh()
Check(NS.SuiteOwnership.Owns("staticPopups") and NS.SuiteOwnership.Owned("staticPopups"),
    "the contract lost the popup module's ownership")
Check(not released[popupButtons[1]] and not released[popupButtons[2]] and popupButtons[1].normal.alpha == 0,
    "the skin gave the popup buttons back while the popup module paints the panel")
Check(not actionReleased[popup.CloseButton], "the skin gave the popup close button back to Blizzard")
skinned[popupButtons[1]] = 0
local closeAdoptions = adopted[popup.CloseButton]
popup:SetupButtons()
popup:SetupCloseButton({ closeButton = true })
Check(skinned[popupButtons[1]] > 0 and adopted[popup.CloseButton] == closeAdoptions + 1,
    "a popup the Suite module paints lost its button skin on setup")
local legacySkins = skinned[legacy]
UIPanelButton_OnShow(legacy)
Check(skinned[legacy] == legacySkins + 1, "the popup module's look stopped the legacy button skin")

-- The module stops: the popups stay styled.
owned = false
skinned[popupButtons[1]] = 0
Buttons.Refresh()
Check(skinned[popupButtons[1]] > 0, "the skin lost the popup buttons after the module stopped")
local adoptions = adopted[popup.CloseButton]
popup:SetupCloseButton({ closeButton = true })
Check(adopted[popup.CloseButton] == adoptions + 1, "a popup close button was not adopted again")

-- "Utility windows and dialogs" is the panels' switch. The buttons follow the Blizzard windows switch like every other
-- button of this adapter, so a popup first opened in combat (death) looks like every later one.
utility = false
for _, moduleOwns in ipairs({ false, true }) do
    owned = moduleOwns
    Buttons.Disable()
    local fresh = PopupButton("StaticPopup1Button1")
    popup.ButtonContainer.Buttons = { fresh }
    assert(Buttons.Apply())
    Check(skinned[fresh] and fresh.normal.alpha == 0, "popup buttons waited for a popup outside combat")
    local primed = skinned[fresh]
    locked = true
    popup:SetupCloseButton({ closeButton = true })
    popup:SetupButtons()
    Check(skinned[fresh] == primed and fresh.normal.alpha == 0, "a popup opened in combat changed its buttons")
    locked = false
    popup:SetupButtons()
    Check(skinned[fresh] > primed and fresh.normal.alpha == 0, "a popup opened after combat lost its button skin")
end
utility, owned = true, false

print("Suite skin popup handoff: " .. checks .. " checks passed")
