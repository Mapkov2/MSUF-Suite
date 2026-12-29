local _, NS = ...

-- Addons such as OneForAll use Blizzard's generated Settings rows instead of
-- their own canvas. Those rows have Blizzard source locations, so ownership
-- must follow the selected addon category and the row-pool lifecycle.
local SettingsSkin = {}
NS.AddonSettings = SettingsSkin
local Skins, Safety = NS.AddonSkins, NS.Safety
local state = { owner = "addon-skin:native-settings" }
local mode = { rootSurface = false, allowImplicitProtected = false, maxDepth = 4, maxNodes = 96 }
local listening = false

local function Release()
    if not state.id then return end
    NS.GenericWindows.Disable(state.owner)
    NS.AddonSkinVisuals.Release(state.owner)
    state.id, state.applied = nil, false
end

local PaintRows
local function Row(_, row)
    if not state.id or not Skins.IsEnabled(state.id) then return end
    -- The job queue waits for the end of combat.
    if NS.IsCombatLocked() then NS.Registry.QueueJob(PaintRows) return end
    if NS.GenericWindows.ApplyDescendant(row, state.owner, mode) then
        NS.AddonSkinVisuals.Tree(row, state.owner)
        state.applied = true
    end
end

PaintRows = function()
    if state.scrollBox then state.scrollBox:ForEachFrame(function(row) Row(state, row) end) end
end

-- Pages share one list. Moving between two addons keeps it, or its page fade would stop midway.
local function Listen(scrollBox)
    if state.scrollBox == scrollBox then return end
    if state.scrollBox then NS.AdapterKit.UnregisterRowCallback(state.scrollBox, state.event, state) end
    state.scrollBox, state.event = scrollBox, scrollBox and NS.AdapterKit.RegisterRowCallback(scrollBox, Row, state)
end

-- The list of the selected addon page, or nil when this adapter does not paint it.
local function OwnedList()
    local panel = rawget(_G, "SettingsPanel")
    local category = Safety.Read(panel, "GetCurrentCategory")
    local id = Skins.ResolveApp(Safety.Read(category, "GetName"))
    if not id or not Skins.IsEnabled(id) or Skins.cooperative[id] then return end
    state.id = id
    -- The native Settings adapter already owns these controls when enabled.
    -- Let its skin win; disabling an addon skin never steals that owner.
    if NS.DB.blizzardWindowsEnabled ~= false and NS.DB.skins.settings ~= false then state.applied = true return end
    local list = Safety.Read(panel, "GetSettingsList")
    local scrollBox = Safety.Field(list, "ScrollBox")
    if NS.AddonSkinVisuals.Safe(scrollBox) and Safety.HasMethod(scrollBox, "ForEachFrame") then return scrollBox end
end

local Refresh
local function CategoryChanged() NS.Registry.QueueJob(Refresh) end

Refresh = function()
    local enabled = Skins.IsEnabled() == true
    if enabled ~= listening then
        if enabled then EventRegistry:RegisterCallback("Settings.CategoryChanged", CategoryChanged, SettingsSkin)
        else EventRegistry:UnregisterCallback("Settings.CategoryChanged", SettingsSkin) end
        listening = enabled
    end
    Release()
    local scrollBox = enabled and OwnedList() or nil
    Listen(scrollBox)
    if not scrollBox then return end
    NS.AddonSkinVisuals.UseLook(state.owner, Skins.GetLook(state.id))
    NS.Registry.CancelJob(PaintRows)
    PaintRows()
end

function SettingsSkin.IsApplied(id) return state.id == id and state.applied == true end
function SettingsSkin.ReleaseAddon(id)
    if state.id == id then Release() Listen() end
    if Skins.IsEnabled() and not Skins.cooperative[id] then NS.Registry.QueueJob(Refresh) end
end

local function Changed()
    if listening or Skins.IsEnabled() then NS.Registry.QueueJob(Refresh) end
end
NS.Registry.AddListener(SettingsSkin, Changed)
NS.Registry.QueueJob(Refresh)
