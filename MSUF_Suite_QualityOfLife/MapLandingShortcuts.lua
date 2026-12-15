local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
local M = {}
local ID = "mapLandingShortcuts"

-- A right-click on Blizzard's expansion button opens the shortcuts; its left click stays Blizzard's.
-- Right button free: wow-ui-source live 18c6d677 (12.1.5.70391) Blizzard_Minimap/Mainline/Minimap.lua:836 no RegisterForClicks, :982 OnClick, .xml:239
local function Wanted(c)
    return c.showVault or c.showJournal or c.showMap
end

-- The Great Vault and Adventure Guide openers live in [Bootstrap] files of
-- their load-on-demand addons, which the Retail client loads at login.
-- Blizzard's Lua runs through Dispatch, so an error there stays its own.
local function CanJournal()
    local ok, allowed = S.Dispatch(NS.Finish, CanShowEncounterJournal)
    return ok == true and S.Public(allowed) and allowed == true
end

local function Run(callback, ...)
    if not NS.IsCombatLocked() then S.Dispatch(NS.Finish, callback, ...) end
end

-- Blizzard's context menu (S.ContextMenu, MSUF_Suite_Modules/Dialogs.lua). UIParent owns it: Blizzard closes
-- a menu whose owner hides (Blizzard_Menu/Menu.lua:2434), and a mouseover expansion button hides off the map.
local function OpenMenu()
    S.ContextMenu(UIParent, function(_, root)
        root:CreateTitle(S.Text("Expansion shortcuts"))
        local locked = NS.IsCombatLocked()
        local c = M.config
        if c.showVault then
            local entry = root:CreateButton(S.Text("Great Vault"), function()
                Run(WeeklyRewards_ShowUI)
            end)
            entry:SetEnabled(not locked)
        end
        if c.showJournal then
            local entry = root:CreateButton(S.Text("Adventure Guide"), function()
                if CanJournal() then Run(ToggleEncounterJournal) end
            end)
            entry:SetEnabled(not locked and CanJournal())
        end
        if c.showMap then
            -- ToggleWorldMap would run the map's display-state code in this call (S.TogglePanel).
            local entry = root:CreateButton(S.Text("World map"), function()
                S.TogglePanel("worldMap")
            end)
            entry:SetEnabled(not locked)
        end
    end)
end

-- Hooks cannot be removed: they act only while the module runs and wants an entry.
local function Active() return M.active == true and Wanted(M.config) end

local function OnMouseUp(_, button)
    if button == "RightButton" and Active() then OpenMenu() end
end

-- Blizzard's OnEnter (Minimap.lua:995-1004) shows its tooltip first; the hint joins it while it owns it.
local function OnEnter(native)
    if Active() and GameTooltip:IsOwned(native) then
        GameTooltip:AddLine(S.Text("Right-click: Shortcuts"))
        GameTooltip:Show()
    end
end

local function Attach(self)
    if NS.IsCombatLocked() then
        self.context:Event("PLAYER_REGEN_ENABLED", Attach, IN_COMBAT)
        return
    end
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    local native = _G.ExpansionLandingPageMinimapButton
    if not native or NS.Safety.IsForbidden(native) then return end
    if self.native ~= native then
        self.native = native
        native:HookScript("OnMouseUp", OnMouseUp)
        native:HookScript("OnEnter", OnEnter)
    end
    self.context:RemoveEvent("ADDON_LOADED")
end

local function OnLoaded(self)
    -- The landing button can be created by different LoadOnDemand addons
    -- across client builds. ADDON_LOADED is removed as soon as it exists.
    if _G.ExpansionLandingPageMinimapButton then Attach(self) end
end

function M:Enable()
    self.context:Event("PLAYER_ENTERING_WORLD", Attach, IN_COMBAT)
    self.context:Event("ADDON_LOADED", OnLoaded, IN_COMBAT)
    Attach(self)
end

function M:Refresh()
    Attach(self)
end

S.Install(ID, M)
