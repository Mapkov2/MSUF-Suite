-- Blizzard's Inspect window and the server behind it, as both clients run them (Blizzard_InspectUI.lua, Mainline for
-- Retail and Camelot for Forever). InspectUnit names the unit after its request. INSPECT_READY opens the window only
-- for the player this unit names by then, and only the window's OnHide forgets the unit; hiding a hidden window runs
-- nothing. The caller provides UnitGUID and C_Timer and forwards INSPECT_READY to the module under test.
return function(isForever, onReady)
    local window = { shown = false }
    local server = { requests = {}, answers = .2 }
    function window:IsShown() return self.shown end
    function window:Close()
        if not self.shown then return end
        self.shown, self.unit = false, nil
        ClearInspectPlayer()
    end
    InspectFrame = window
    CanInspect = function(unit) return UnitGUID(unit) ~= nil end
    NotifyInspect = function(unit)
        local guid = assert(UnitGUID(unit), "inspected nobody")
        server.requests[#server.requests + 1] = guid
        if not server.answers then return end
        C_Timer.After(server.answers, function()
            server.data = guid
            if window.unit and UnitGUID(window.unit) == guid then window.shown = true end
            onReady(guid)
        end)
    end
    ClearInspectPlayer = function() server.data = nil end
    -- /inspect and the unit menus end here.
    InspectUnit = function(unit)
        window:Close()
        if CanInspect(unit) then
            NotifyInspect(unit)
            window.unit = unit
        elseif isForever() then
            window.unit = nil
        end
    end
    function server.Count(guid)
        local count = 0
        for _, asked in ipairs(server.requests) do if asked == guid then count = count + 1 end end
        return count
    end
    return window, server
end
