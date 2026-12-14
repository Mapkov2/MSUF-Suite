local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
for _,client in ipairs({"Mainline", "Forever"}) do
    local W = H.New(root, client)
    local S, G = W.S, W.G
    local tracking, calendar = W.cluster.Tracking, G.GameTimeFrame
    tracking.Button:SetSize(23, 23)
    H.Enable(W, {captured=true,showTracking=true,showCalendar=true,infoCalendarDay=false,infoClock=false})
    W.Step()
    local t, c = tracking:GetParent(), calendar:GetParent()
    assert(W.config.trackingIcon == 2 and W.config.calendarIcon == 2, client .. " default symbols")
    assert(t.symbolBadge:IsShown() and c.symbolBadge:IsShown())
    for index=2,12 do
        local preset = assert(W.Suite.MinimapStylePresets[index])
        assert(preset.trackingIcon>=2 and preset.trackingIcon<=5)
        assert(preset.calendarIcon>=2 and preset.calendarIcon<=5)
        assert(preset.showTracking==nil and preset.showCalendar==nil and preset.infoCalendarDay==nil)
    end
    local function set(key,value)
        assert(S.Set("minimap",key,value))
        W.Step()
    end
    local old, other = c:GetWidth(), t:GetWidth()
    set("buttonCalendarScale",200)
    assert(c:GetWidth() == 2*old and t:GetWidth() == other, "calendar size must be independent")
    set("buttonCalendarScale",100)
    for mode=2,5 do
        set("trackingIcon",mode)
        assert(not c.symbolBadge or c.symbolBadge.icon.coords[3]>.49)
        set("calendarIcon",mode)
        local a,b = t.symbolBadge, c.symbolBadge
        assert(a:IsShown() and b:IsShown() and not a:IsMouseEnabled() and not b:IsMouseEnabled())
        assert(a.icon.texture:find("MinimapSymbols.tga",1,true))
        assert(a.icon.coords[1]==((mode-2)*64+1)/256 and a.icon.coords[4]<.5 and b.icon.coords[3]>.5)
        assert(tracking:GetParent()==t and calendar:GetParent()==c)
    end
    G.C_Calendar.GetNumPendingInvites = function() return 1 end
    W.Event("CALENDAR_UPDATE_PENDING_INVITES")
    assert(not c.symbolBadge.icon:IsShown())
    G.C_Calendar.GetNumPendingInvites = function() return 0 end
    W.Event("CALENDAR_UPDATE_PENDING_INVITES")
    assert(c.symbolBadge.icon:IsShown())
    set("infoCalendarDay",true)
    assert(not c:IsShown())
    set("infoCalendarDay",false)
    set("trackingIcon",1)
    assert(not t.symbolBadge:IsShown() and c.symbolBadge:IsShown())
    set("calendarIcon",1)
    assert(not c.symbolBadge:IsShown())
    set("enabled",false)
    assert(not t:IsShown() and not c:IsShown())
end
print("Minimap symbols: independent art, input, pending invitations, date text, default and release passed")
