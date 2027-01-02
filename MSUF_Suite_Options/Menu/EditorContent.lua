local _, P = ...
P.Suite.Menu.EditorNamespace = P
local busy, ready, lastReason = false, false, nil
local native = "MSUF_Suite_EditorContent"
-- quiet: the editor preload says nothing, so the first Suite page still reports a failed load.
function P.LoadEditors(quiet)
    if ready then return true end
    -- Search, focus and lazy namespace reads can arrive after the menu was opened.
    if busy or P.Combat() then return false end
    busy = true
    local _, reason = C_AddOns.LoadAddOn(native)
    busy = false
    if not ready and not quiet then
        local message = P.Suite.Client.LoadReasonText(reason, P.Tr("not loaded"))
        if message ~= lastReason then
            P.Suite.Print(native .. ": " .. message)
            lastReason = message
        end
    end
    return ready
end

-- Prepare the companion and indexes on the loading screen or the first menu open.
-- A refused load stays retryable. Each page still builds its own frames on demand.
local prepared
function P.PreloadEditors()
    if prepared or P.Combat() or not P.LoadEditors(true) then return end
    P.NameplatesRegistry.BuildIndexes()
    prepared = true
end

local pending
local function WarmEditors()
    pending = nil
    P.Suite.Dispatch(P.PreloadEditors)
end

-- Warm preset data on menu show, in a different frame from the editor companion.
-- The loader handles missing or already loaded presets. No profiles are decoded here.
function P.EditorSession(open)
    if not open then
        if pending then pending:Cancel() pending = nil end
    elseif not P.Combat() then
        P.Suite.Presets.Load()
        if not prepared and not pending then pending = P.MenuTimer.NewTimer(0, WarmEditors) end
    end
end

-- The companion publishes its search callback after its routing code has loaded.
function P.LoadEditorSearchRows()
    if P.LoadEditors() then return P.AppendEditorSearchRows end
end

function P.BeginEditorContent()
    busy = true
end
function P.FinishEditorContent()
    busy, ready = false, true
    setmetatable(P, nil)
end

-- A slash command or external link can focus a section before the host first builds its page.
-- The companion replaces these public hooks as it loads, so a warm focus calls the owner directly.
local menu = P.Suite.Menu
local function Missing(name)
    if lastReason ~= name then
        P.Suite.Print(native .. "." .. name .. ": " .. P.Tr("not loaded"))
        lastReason = name
    end
    return false
end

local function ColdFocus(method)
    local function Forward(...)
        if not P.LoadEditors() then return false end
        local handler = menu[method]
        if not handler or handler == Forward then return Missing(method) end
        return handler(...)
    end
    return Forward
end
menu.FocusSection = ColdFocus("FocusSection")
menu.FocusOwnedTool = ColdFocus("FocusOwnedTool")
menu.FocusQualityOfLifeModule = ColdFocus("FocusQualityOfLifeModule")
menu.FocusMeterWindow = ColdFocus("FocusMeterWindow")
menu.FocusActionBar = ColdFocus("FocusActionBar")
menu.FocusCooldownBar = ColdFocus("FocusCooldownBar")

local provided, declare = {}, P.RegisterPage
function P.DeclarePage(spec)
    provided[spec.key] = spec
    declare(spec)
end
function P.RegisterPage(spec)
    local shell = assert(provided[spec.key], spec.key)
    for k, v in pairs(spec) do
        if type(v) == "function" then shell[k] = v end
    end
end

function P.EditorPageAction(key, method)
    local function Forward(...)
        if not P.LoadEditors() then return false end
        local handler = provided[key][method]
        if not handler or handler == Forward then return Missing(key .. "." .. method) end
        return handler(...)
    end
    return Forward
end

P.EditorTargets = {}
local function Target(name, owner, also)
    P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite." .. name, function(page, target)
        if not target or owner and page ~= owner and page ~= also then return end
        if not owner and not (type(target.controlId) == "string" and target.controlId:find("action", 1, true)) then return end
        if not P.LoadEditors() then return end
        local resolve = P.EditorTargets[name]
        if resolve then return resolve(page, target) end
    end)
end
Target("HUDOverflowAction", "suite_hud")
Target("NavigationPreviewViews", "suite_qualityOfLife")
Target("QoLCombinedValues", "suite_qualityOfLife", "gameplay")
Target("QoLAccordions")
