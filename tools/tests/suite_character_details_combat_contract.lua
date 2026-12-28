-- A visible safe dossier reads and paints in combat, without hidden work.
local root = assert(arg[1], "Suite root required")
local file=assert(io.open(root .. "/tools/tests/suite_character_stats_dr_contract.lua","rb"))
local source=file:read("*a"); file:close()
local stop=assert(source:find('details.Apply(characterFrame, "character", "details")',1,true))
local H=assert(loadstring(source:sub(1,stop-1) .. [[
return { NS=NS, Details=details, Core=RatingCore, root=characterFrame, Object=Object, timers=timers,
    Reads=function() return reads end, SetCombat=function(value) combatLocked=value end,
    RunNext=function() assert(table.remove(timers, 1))() end }
]],"@character_details_combat_fixture"))()
local checks=0
local function Check(value,message) assert(value,message); checks=checks+1 end
InCombatLockdown=function() return false end
local wake
C_Timer={After=function(delay, callback)
    assert(delay==0 and not wake, "unexpected dossier wake-up")
    wake=callback
end}
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
H.SetCombat(true)
H.Details.Apply(H.root,"character","details")
local view=H.Details.views[H.root]
Check(view and view.panel:IsShown() and H.Reads()==16,"cold combat open lost dossier or item data")
-- Verify live slot identities after a hidden interval without clearing and
-- refilling the same private text and textures, even on a direct Apply.
do
    local writes, before = 0, H.Reads()
    local function Observe(object, method)
        local old = object[method]
        object[method] = function(...) writes = writes + 1; return old(...) end
    end
    for _, row in ipairs(view.rows) do
        Observe(row.icon, "SetTexture")
        for _, name in ipairs({ "name", "level", "meta", "track" }) do
            Observe(row[name], "SetText")
            Observe(row[name], "SetTextColor")
        end
    end
    for _, name in ipairs({ "identity", "subtitle", "specialization", "average", "summary", "checkText", "footer" }) do
        Observe(view[name], "SetText")
        Observe(view[name], "SetTextColor")
    end
    Observe(view.accent, "SetColorTexture")
    view.host:Hide()
    Check(not view.registered and writes == 0, "hide cleared owned dossier values")
    H.Details.Apply(H.root, "character", "details")
    Check(H.Reads() == before + 16 and writes == 0, "warm apply repeated slot reads or stable labels")
    local saved = GetInventoryItemDurability
    view.host:Hide()
    GetInventoryItemDurability = function(id) return id == 3 and 10 or 50, 100 end
    view.host:Show()
    Check(view.bySlot[3].level:GetText():find("10%%") and writes > 0 and writes < 6,
        "reopening missed or repainted unrelated durability")
    GetInventoryItemDurability = saved
    local get = H.NS.Theme.GetColor
    H.NS.Theme.GetColor = function(token)
        if token == "title" then return .19, .39, .87, .93 end
        return get(token)
    end
    writes = 0
    H.Details.Refresh(view)
    Check(writes > 0, "palette change did not update owned colors")
    writes = 0
    H.Details.Refresh(view)
    Check(writes == 0, "unchanged palette repainted owned labels")
    H.NS.Theme.GetColor = get
end
view.host:Hide()
local reads=H.Reads()
H.Details.Refresh(view)
view.host.scripts.OnEvent(view.host,"PLAYER_EQUIPMENT_CHANGED",1)
Check(H.Reads()==reads and not view.registered,"hidden dossier performed item reads or retained events")
view.host:Show()
Check(view.panel:IsShown() and H.Reads()>reads,"combat reopen hid the configured dossier")
local layouts = 0
H.NS.GearAnnotations.ApplyLayout = function() layouts = layouts + 1 end
local function ChangeSlot()
    view.host.scripts.OnEvent(view.host, "PLAYER_EQUIPMENT_CHANGED", 1)
    H.RunNext()
end
reads = H.Reads()
ChangeSlot()
Check(layouts == 0 and H.Reads() == reads + 1, "slot refresh repeated stable presentation work")
H.root.scripts.OnSizeChanged(H.root)
ChangeSlot()
Check(layouts == 1, "native root resize kept an obsolete presentation")
reads=H.Reads()
view.host.protected=true
H.Details.Refresh(view)
Check(H.Reads()==reads,"protected dossier entered the painting pass at combat edge")
view.host.protected=nil
function view.host:IsForbidden() return self.forbidden == true end
view.host.forbidden=true
H.Details.Refresh(view)
Check(H.Reads()==reads,"forbidden dossier entered the painting pass")
view.host.forbidden=nil
for _, kind in ipairs({"explicit","forbidden"}) do
    local guarded=H.Object()
    function guarded:IsProtected() return kind=="explicit",kind=="explicit" end
    function guarded:IsForbidden() return kind=="forbidden" end
    H.Details.Apply(guarded,"character","guarded")
    Check(not H.Details.views[guarded],"cold dossier attached to unsafe " .. kind .. " root")
end
H.SetCombat(false)
if wake then wake() end

-- The Suite dock takes only the skin's supplemental dossier. The native
-- character frame, close skin, model, slot scripts and Basic preference survive.
CharacterFrame = H.root
local ownsDossier, restored, closeReleases = false, 0, 0
MSUFSuite = { Suite = { OwnsBlizzardSurface = function(surface) return surface == "characterDossier" and ownsDossier end } }
H.NS.CharacterDetails = H.Details
H.NS.CharacterPanel = {
    owners = { blizzardWindows = { active = true, owner = "details" } },
    Apply = function(owner) H.Details.Apply(H.root, "character", owner) end,
}
H.NS.Adapters = { Refresh = function() error("character dossier handoff rebuilt unrelated windows") end }
H.NS.GearAnnotations.RestoreLayout = function(v)
    if v == view then restored = restored + 1 end
end
H.root.CloseButton = H.Object()
H.NS.WindowActionSkin.Disable = function(frame)
    if frame == H.root.CloseButton then closeReleases = closeReleases + 1 end
end
local function NativeWrite() error("dossier ownership modified a native frame") end
H.root.Show, H.root.Hide, H.root.SetPoint = NativeWrite, NativeWrite, NativeWrite
CharacterModelScene, CharacterMainHandSlot = H.Object(), H.Object()
CharacterModelScene.Show, CharacterModelScene.Hide, CharacterModelScene.SetParent = NativeWrite, NativeWrite, NativeWrite
CharacterMainHandSlot.SetScript, CharacterMainHandSlot.SetParent, CharacterMainHandSlot.Hide = NativeWrite, NativeWrite, NativeWrite
H.NS.DB.characterDetails.view = "list"
H.Details.Apply(H.root, "character", "details")
Check(view.active and view.panel:IsShown() and view.registered, "Basic list did not start with its dossier")

ownsDossier = true
local ownership = H.NS.SuiteOwnership
ownership.Refresh("after")
Check(view.active, "the dossier yielded after the Suite dock started")
ownership.Refresh("before")
Check(not view.active and not view.host:IsShown() and not view.registered and restored > 0,
    "the dossier or its native layout survived the Suite handoff")
Check(H.Details.GetView() == "list" and H.Details.IsModern() and closeReleases == 0,
    "the handoff altered the Basic preference, native stat styling or close skin")

local originalClient, originalCore = H.NS.Client, H.NS.SuiteCore
local notify = H.NS.Registry.NotifyListeners
local applies, reloads = 0, 0
H.NS.Client = { isForever = true, modernEquipment = false }
H.NS.SuiteCore = function()
    return { Suite = { Apply = function(module)
        assert(module == "characterPanel" and H.Details.GetView() == "classic")
        applies = applies + 1
    end } }
end
local reload = ReloadUI
ReloadUI = function() reloads = reloads + 1 end
H.NS.Registry.NotifyListeners = function(domain, key) assert(domain == "characterDetails" and key == "view") end
Check(H.Details.SetView("classic") and applies == 1 and reloads == 0,
    "Forever Suite view change reloaded instead of applying")
H.NS.Client, H.NS.SuiteCore, ReloadUI = originalClient, originalCore, reload
H.NS.Registry.NotifyListeners = notify
H.NS.DB.characterDetails.view = "list"

H.SetCombat(true)
ownsDossier = false
local coldRoot, beforeReads = H.Object(), H.Reads()
H.Details.Apply(coldRoot, "character", "details")
Check(not H.Details.views[coldRoot] and H.Reads() == beforeReads, "queued Basic mode created a dossier in combat")
H.SetCombat(false)
ownership.Refresh("before")
Check(not view.active, "Basic took its dossier back before the Suite dock stopped")
ownership.Refresh("after")
Check(view.active and view.panel:IsShown() and view.registered and H.Details.GetView() == "list",
    "returning to Basic did not restore the saved list view")

view.host:Hide()
local beforeClaim = restored
ownsDossier = true
ownership.Refresh("before")
Check(not view.active and restored > beforeClaim, "a hidden Basic dossier retained its layout on takeover")
ownsDossier = false
ownership.Refresh("after")

H.Details.Disable(H.root,"details")
Check(not view.registered and not view.host:IsShown(),"disabled dossier retained work")
Check(closeReleases == 1, "full adapter disable did not release the close skin")
-- Forever keeps the native equipment pane and reads its extra ranged slot.
H.NS.Client.modernEquipment, H.NS.Client.isForever = false, true
H.NS.DB.characterDetails.expanded = true
H.NS.EquipmentInfo.Check = function() error("Retail enchant checks reached Forever") end
C_PaperDollInfo.GetInspectItemLevel = function() error("Retail inspect average reached Forever") end
InspectPaperDollFrame, InspectRangedSlot = H.Object(), H.Object()
local inspect = H.Object({ unit = "target", ModeTabs = H.Object() })
function inspect:GetRight() return 398 end
function inspect.ModeTabs:GetRight() return 462 end
reads = H.Reads()
H.Details.Apply(inspect, "inspect", "details")
local dossier = H.Details.views[inspect]
Check(dossier and dossier.panel:IsShown() and H.Reads() == reads + 17,
    "Forever Inspect did not show the equipment list with its native ranged slot")
Check(dossier.bySlot[18] and not dossier.averageLabel:IsShown() and dossier.sidecarGap == 64,
    "Forever Inspect overlapped its tabs or painted a Retail header")
H.Details.Disable(inspect, "details")
Check(not dossier.host:IsShown() and not dossier.registered, "Forever Inspect retained hidden work")
-- The second value of UnitName is the surname on Forever and the realm on Retail.
do
    local unitName, header = UnitName, H.NS.SuiteCore().CharacterHeader
    local retail = header.Name
    Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
    local second
    UnitName = function() return "Mira", second end
    for _, case in ipairs({ { "Stone", "Mira Stone" }, { "", "Mira" }, { nil, "Mira" } }) do
        second = case[1]
        for _, forever in ipairs({ true, false }) do
            header.Name = forever and H.Core(true).CharacterHeader.Name or retail
            H.Details.Apply(inspect, "inspect", "details")
            local shown = dossier.identity:GetText()
            Check(shown == (forever and case[2] or "Mira"), (forever and "Forever" or "Retail") .. " dossier shows " .. tostring(shown) .. " for Mira Stone")
            H.Details.Disable(inspect, "details")
        end
    end
    UnitName, header.Name = unitName, retail
end

-- Item data that arrives after the window opened settles its row, also when
-- another slot was read again while it was still on its way.
do
    local ready, scenario
    local link = "|Hitem:4242:0:0:0:0:0:0:0:60|h[Helmet]|h"
    GetInventoryItemTexture = function(_, slot) return slot == 1 and 42 or nil end
    GetInventoryItemID = function(_, slot) return slot == 1 and 4242 or nil end
    GetInventoryItemQuality = function(_, slot) return slot == 1 and 3 or nil end
    GetInventoryItemLink = function(_, slot)
        return slot == 1 and (ready or scenario ~= "link") and link or nil
    end
    MSUFSuite.Skin, ITEM_QUALITY_COLORS = {}, {}
    C_TooltipInfo = { GetInventoryItem = function() return { lines = {} } end }
    Enum = Enum or {}
    Enum.TooltipDataLineType = Enum.TooltipDataLineType or {}
    local function HasItem() return ready or scenario ~= "item" end
    C_Item = {
        RequestLoadItemDataByID = function() end,
        GetItemInfo = function() if HasItem() then return "Helmet", link, 3, 60 end end,
        GetDetailedItemLevelInfo = function() return HasItem() and 60 or nil end,
        GetItemNumSockets = function() return scenario == "gem" and 1 or 0 end,
        GetItemGemID = function() return 5252 end,
        GetItemGem = function() if ready then return "Gem", "item:5252:" end end,
        GetItemIconByID = function() return ready and 10 or nil end,
        GetItemUpgradeInfo = function() end,
        GetItemStats = function() end,
    }
    C_PaperDollInfo.GetInspectItemLevel = function() end
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/EquipmentInfo.lua"))("MSUF_Suite_Skin", H.NS)
    local function Drain()
        local count = #H.timers
        for _ = 1, count do H.RunNext() end
        return count
    end
    for _, forever in ipairs({ true, false }) do
        H.NS.Client.modernEquipment, H.NS.Client.isForever = not forever, forever
        for _, case in ipairs({ "item", "gem", "link" }) do
            ready, scenario = false, case
            local name = (forever and "Forever " or "Retail ") .. case
            local window = H.Object()
            H.Details.Apply(window, "character", "details")
            local late = H.Details.views[window]
            local host, row = late.host, late.bySlot[1]
            local function Fire(event, id) host.scripts.OnEvent(host, event, id, true) end
            Drain()
            Fire("PLAYER_EQUIPMENT_CHANGED", 2)
            Drain()
            Check(late.footer:GetText() == H.NS.L.DOSSIER_PENDING, name .. ": another slot ended the wait")
            Fire("GET_ITEM_INFO_RECEIVED", 7)
            Check(#H.timers == 0, name .. ": an unrelated item refreshed the dossier")
            ready = true
            local id = case == "gem" and 5252 or 4242
            Fire("GET_ITEM_INFO_RECEIVED", id)
            Fire("ITEM_DATA_LOAD_RESULT", id)
            Check(Drain() == 1, name .. ": late item data did not refresh the dossier once")
            Check(row.name:GetText() == "Helmet" and row.level:GetText():find("60", 1, true) and not row.audit.pending
                and late.footer:GetText() ~= H.NS.L.DOSSIER_PENDING, name .. ": the row kept waiting")
            Check(next(late.pending) == nil, name .. ": settled items stayed tracked")
            H.Details.Disable(window, "details")
        end
    end
end
do
    local ns, config, frame = H.NS, H.NS.DB.characterDetails, H.Object()
    local dir = root .. "/MSUF_Suite_Skin/Adapters/"
    ns.ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end }
    ns.Theme.IsSolidScope = function() return false end
    ns.GearGeometry.CanLayout = function(widget) return widget ~= nil end
    ns.Client.modernEquipment, ns.Client.isForever = false, true
    assert(loadfile(dir .. "PaperDollChrome.lua"))("MSUF_Suite_Skin", ns)
    assert(loadfile(dir .. "GearAnnotations.lua"))("MSUF_Suite_Skin", ns)
    CharacterChestSlot = H.Object()
    local read = ns.EquipmentInfo.Read
    ns.EquipmentInfo.Read = function(...)
        local info = read(...)
        info.enchanted, info.sockets, info.gems = true, 2, 1
        return info
    end
    config.view, config.inlineGear, config.showUpgradeTrack = "classic", true, true
    config.showItemLevel, config.showDurability = false, false
    local function Detail(enchants, gems)
        config.showEnchants, config.showGems = enchants, gems
        H.Details.Apply(frame, "character", "details")
        return H.Details.views[frame]
    end
    local v = Detail(true, false)
    local badge = v.bySlot[5].levelBadge
    Check(badge and badge.detailFrame:IsShown() and badge.detailText.text:find("checkmark"), "Forever hid the enchant badge")
    Detail(false, true)
    Check(badge.detailText.text == "1/2", "Forever hid the socket count or kept the enchant")
    local before = H.Reads()
    Detail(false, false)
    Check(not v.registered and not badge.detailFrame:IsShown() and H.Reads() == before, "unsupported upgrades kept Forever gear work")
    Detail(true, true)
    Check(v.registered and badge.detailFrame:IsShown() and badge.detailText.text:find("1/2"), "Forever badges did not resume")

    -- Applying a Basic profile reuses the visible window and its native slots.
    CharacterHeadSlot = H.Object()
    local percent, links, getLink = 50, 0, GetInventoryItemLink
    GetInventoryItemDurability = function(slot) if slot == 1 then return percent, 100 end end
    GetInventoryItemLink = function(...) links = links + 1 return getLink(...) end
    config.view, config.showItemLevel, config.showDurability = "modern", true, true
    Detail(true, true)
    local head = v.bySlot[1]
    local marks = head.levelBadge
    local function ChangeDurability(value, visible)
        local beforeLinks = links
        percent = value
        Check(v.host.events.UPDATE_INVENTORY_DURABILITY, "Forever dropped durability events")
        v.host.scripts.OnEvent(v.host, "UPDATE_INVENTORY_DURABILITY")
        H.RunNext()
        Check(head.level:GetText() == "60\n" .. value .. "%" and links == beforeLinks, "wrong durability row or full inventory read")
        Check(head.levelBadge == marks and marks.frame:IsShown() == visible and marks.detailFrame:IsShown() == visible
            and marks.durFrame:IsShown() == visible, "Forever durability ignored inline badge visibility")
        if visible then Check(marks.durText:GetText() == value .. "%", "Forever badge kept stale durability") end
    end
    ChangeDurability(75, true)
    config.view = "list"
    Detail(true, true)
    Check(v.panel:IsShown() and not marks.frame:IsShown() and not marks.durFrame:IsShown() and not marks.detailFrame:IsShown(),
        "Forever List did not hide Modern badges")
    ChangeDurability(85, false)
    config.inlineGear = false
    Detail(true, true)
    H.SetCombat(true)
    ChangeDurability(95, false)
    H.SetCombat(false)
    config.view, config.inlineGear = "modern", true
    Detail(true, true)
    ChangeDurability(100, true)
end
print("Character dossier combat and Forever: " .. checks .. " checks")
