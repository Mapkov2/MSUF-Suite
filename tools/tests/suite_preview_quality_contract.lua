local root = assert(arg[1])
local originalLoad, P = loadfile
local mutations = {
    bank = { "Pages/Bags/BagsPreview.lua", 'ui:Focus(Bank(ui) and "bank" or "search")', 'ui:Focus("search")' },
    icons = { "Pages/Bags/BagsPreview.lua", 'slot.icon:SetTexture(item.icon)', 'slot.icon:SetTexture(134400)' },
    warm = { "Pages/Bags/BagsPreview.lua", 'and preview.viewportWidth == width and preview.viewportHeight == height then', 'and false then' },
    cdmHidden = { "Pages/CooldownManager/CooldownManagerPreview.lua", 'if not ui.previewBody:IsVisible() or P.Combat() then return end', 'if P.Combat() then return end' },
    cdmDetached = { "Pages/CooldownManager/CooldownManagerWorkspace.lua",
        'not ui.looks or not ui.body:IsVisible() or not P.EditorShell.PageAttached(ui)',
        'not ui.looks or not ui.body:IsVisible()' },
    skinHidden = { "Pages/Appearance/AppearancePreview.lua", 'if frame:IsVisible() then refresh(value) end', 'refresh(value)' },
    chatReady = { "Pages/Chat/ChatPreviewPaint.lua", ' and parts.fontReady == ready', '' },
    chatRegen = { "Pages/Chat/ChatPreview.lua", 'K.Watch({ header = ui.parts.sample, ctx = ui.ctx }, function() Refresh(ui) end)', 'M.TrackRefresh(ui.ctx, function() Refresh(ui) end)\n    Refresh(ui)' },
}
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    local mutation = mutations[arg[3]]
    if mutation and path:find("MSUF_Suite_Options/" .. mutation[1], 1, true) then
        local file = assert(io.open(path, "rb"))
        local source = file:read("*a")
        file:close()
        local a, z = assert(source:find(mutation[2], 1, true))
        chunk = assert(loadstring(source:sub(1, a - 1) .. mutation[3] .. source:sub(z + 1), "@" .. path))
    end
    if path:find("MSUF_Suite_Options/Menu/Bridge.lua", 1, true) then
        return function(addon, namespace)
            P = namespace
            return chunk(addon, namespace)
        end
    end
    return chunk
end
assert(originalLoad(root .. "/tools/tests/suite_menu_ux_contract.lua"))()
loadfile = originalLoad
local originalTimer, queuedTimers = C_Timer, {}
C_Timer = { After = function(delay, callback)
    assert(delay == 0, "preview visibility replay must be a one-frame callback")
    queuedTimers[#queuedTimers + 1] = callback
end }
-- Menu2 mounts every page on the scroll child. A parentless wrapper
-- represents an invalidated page, even if the frame itself is shown.
local scrollChild = CreateFrame("Frame", nil, UIParent)
local function Context(page)
    return { key = page, width = 340, sections = {}, widgets = {}, refreshers = {}, pageItems = {},
        wrapper = CreateFrame("Frame", nil, scrollChild) }
end
local function Refresh(ctx) for _, fn in ipairs(ctx.refreshers) do fn() end end
local function Build(page)
    local ctx = Context(page)
    P.M.pages[page].build(ctx)
    Refresh(ctx)
    return ctx, ctx.suiteWorkspace
end
local paints = 0
-- This sample supplies BagsNewPreview directly, bypassing the normal addon load.
-- Use the same finance formatter as the two clients' Bags module.
P.S.Public, P.S.Finite, P.S.Text = P.Suite.Public, P.Suite.Finite, P.Suite.Text
assert(originalLoad(root .. "/MSUF_Suite_Bags/Finance.lua"))("MSUF_Suite_Bags", { NS = P.Suite, Suite = P.S })
P.S.BagsPaintPreviewWindow = function() paints = paints + 1 end
P.S.BagsStylePreviewLabel = function() end
P.S.SetFont = function() end
P.S.ResolveFont = function() end
P.S.GlobalFontPath = function() return "Global.ttf" end
P.S.BagsPaintPreviewSection = function() end
P.S.BagsPaintPreviewSlot = function(slot, config, item) slot.previewPaintedItem = item end
P.S.BagsNewPreview = function()
    return { width = 700, model = {lineCount=2}, config = { inventoryColumns = 12 },
        items = { [1] = { icon = 134830, itemLevel = 450, count = 1, quality = 3 },
            [15] = { icon = 134845, itemLevel = 500, count = 2, quality = 4 } } }
end
P.S.BagsPreviewIsPanel = function() return false end
P.S.BagsFitPreviewRows = function() end
P.S.BagsPreviewScale = function() return 1 end
P.S.BagsPaintPreviewTool = function() end
P.S.BagsPreviewGeometry = function(g)
    g.width,g.height,g.rows,g.top,g.sidebar,g.panel,g.bottom=620,360,5,122,12,false,74
end
-- The separate reagent bag window (BagsPreviewReagent.lua) stays out of this sample.
P.S.BagsReagentMerged = function() return true end
P.S.BagsPreviewLayout = function()
    local layout = {}
    local group = { key = "all", label = "All items", translate = true }
    for i = 1, 6 do
        layout[i] = { line = 1, column = i - 1, group = group,
            row = { item = { itemID = i, icon = 134829 + i, itemLevel = 450, count = 1, quality = 3 } } }
    end
    return layout
end
C_Item.GetItemQualityColor = function(q) return q / 5, .5, 1 end
-- The Bags sample in the editor shell's preview pane (BagsPreviewPane.lua hands it
-- the pane as its view); a click selects a part (ui:Focus(partKey)).
local focused
local ctx = Context("suite_bags")
local ui = { width = 340, top = 0, selected = "bags", ctx = ctx, header = CreateFrame("Frame"),
    Focus = function(_, section) focused = section end }
P.BuildBagsMenuPreview(ui)
Refresh(ctx)
local preview = ui.bagsPreview
local financeText = P.S.BagsPreviewFinanceText(P.S.Config("bags"))
assert(preview.finance:IsShown() == (financeText ~= ""), "finance strip visibility did not follow Bags settings")
if financeText ~= "" then assert(preview.finance.label:GetText() == financeText, "finance strip lost its text") end
for _, slot in ipairs(preview.slots) do assert(slot.previewPaintedItem and slot.icon.texture and slot.icon.texture ~= 134400, "bag preview still contains question marks") end
local prior = paints
Refresh(ctx)
assert(paints == prior, "unchanged bag preview redrew its chrome")
ui.selected = "bank"
ui.refreshPreview()
assert(not preview.finance:IsShown(), "bank preview showed the inventory finance strip")
assert(preview.nativeBank.slots[15].icon.texture == 134845, "bank preview lost an item after an empty slot")
preview.search.scripts.OnClick()
assert(focused == "bank", "bank search opened inventory settings")
preview.categories.scripts.OnClick()
assert(focused == "bank", "bank categories opened inventory settings")
assert(preview.window:GetWidth() <= preview.width + .5, "the bag sample is wider than its pane")
prior = paints
ui.header:Hide()
Refresh(ctx)
assert(paints == prior, "hidden bags preview repainted")
-- The skin preview owns these engine states. Its wrapper must stop native
-- paint calls when the sample is hidden, without changing runtime states.
local states, statesByFrame, skinPaints = {}, {}, 0
local function Attach(frame)
    local state = { target = frame, refresh = function() skinPaints = skinPaints + 1 end }
    states[#states + 1] = state
    statesByFrame[frame] = state
    return state
end
local skin = { Surface = { Attach = Attach, SkinOwnedButton = Attach,
    Refresh = function(frame) local state = statesByFrame[frame]; state.refresh(state) end },
    Registry = { AddListener = function() end, RemoveListener = function() end },
    Theme = { GetColor = function() return 1, 1, 1 end }, LookPresets = {}, DB = { theme = { look = "custom" } } }
local skinCtx = Context("suite_skin")
P.BuildSkinMenuPreview(skinCtx, P.W.PageBuilder(skinCtx), skin)
local section = skinCtx.skinPreview.section
local skinFocus, priorWorkspace = nil, skinCtx.suiteWorkspace
skinCtx.suiteWorkspace = { Focus = function(_, target) skinFocus = target end }
-- True preview: the Fonts sample carries sample text, not the setting name.
for _, entry in ipairs(skinCtx.skinPreview.labels) do
    assert(entry.region:GetText() ~= "Fonts", "the skin preview still names the Fonts setting")
end
local fonts = skinCtx.skinPreview.handles.fontSample
assert(fonts and fonts.scripts.OnClick, "the Fonts preview link is missing")
fonts.scripts.OnClick(fonts, "LeftButton")
assert(skinFocus == "suite_skin_fonts", "the Fonts sample did not open font settings directly")
skinCtx.suiteWorkspace = priorWorkspace
do
    local bridge, exact = P.Suite.HostBridge
    local open = bridge.OpenExactMenuSetting
    bridge.OpenExactMenuSetting = function(_, page, section, setting)
        exact = page .. ":" .. section .. ":" .. setting
        return true
    end
    skin.DB.theme.iconBorderStyle = "off"
    -- No layer rail: the item stays drawn (its border follows the style) and opens its style.
    assert(not skinCtx.skinPreview.layerButtons, "the skin preview still has a layer rail")
    local item = skinCtx.skinPreview.item
    item.scripts.OnClick(item, "LeftButton")
    bridge.OpenExactMenuSetting = open
    assert(exact == "suite_skin:suite_skin_icons:msufsuite.skin.theme.iconBorderStyle"
        and skin.DB.theme.iconBorderStyle == "off", "disabled item border did not open its style control")
end
for _, state in ipairs(states) do state.refresh(state) end
prior = skinPaints
section:Hide()
for _, state in ipairs(states) do state.refresh(state) end
assert(skinPaints == prior, "hidden skin preview repainted runtime surfaces")
section:Show()
for _, state in ipairs(states) do state.refresh(state) end
assert(skinPaints > prior, "reopened skin preview did not resume its runtime painter")
-- Editor selection passes isolated saved-spec data and keeps profile lists.
P.CDMPage.ui = nil
local sample, renders = nil, 0
P.S.CooldownManagerEditorContext = function(spec, classID) return {spec=spec,classID=classID,bars={}} end
P.S.CooldownManagerRenderPreview = function(_, _, _, _, value)
    sample, renders = value, renders + 1
    return nil
end
local cdmCtx = Build("suite_cooldownManager")
local cdm = assert(P.CDMPage.ui, "attached CDM page did not activate")
assert(cdm.ctx == cdmCtx and cdm.live and renders > 0, "visible CDM canvas did not render")
local saved = P.S.Config("cooldownManager")
local lists = saved.listsData
-- The editor page builds its class and specialization lists when Specialization (in More) first opens.
if not cdm.classPicker then cdm.openSpecialization() end
cdm.classPicker.set(9)
assert(sample and sample.spec == 265 and sample.classID == 9,
    "selected specialization did not reach the isolated CDM canvas")
assert(saved.listsData == lists, "class selector changed saved CDM lists")
cdm.classPicker.set(0)
assert(sample == nil and P.CDMPage.targetSpec == nil, "character selection did not restore the CDM canvas")
prior = renders
-- The fixture's Hide only flips visibility. Exercise the paint guard
-- while still live, then deliver OnHide before the queued layout check.
cdm.previewBody:Hide()
cdm.PaintPreview()
assert(renders == prior, "hidden CDM canvas rendered")
cdm.previewBody:GetScript("OnHide")(cdm.previewBody)
assert(not cdm.live and not cdm.cdmLayoutPending, "CDM hide retained a pending layout")
-- A late OnShow from a retired wrapper must not claim the editor.
cdmCtx.wrapper.parent = nil
cdm.previewBody:Show()
cdm.previewBody:GetScript("OnShow")(cdm.previewBody)
assert(not cdm.live and not cdm.cdmLayoutPending and renders == prior, "detached CDM page reactivated")
-- The generic fixture previously tried a missing Chat addon. Reset only
-- this isolated preview helper to model a genuinely cold menu open.
assert(originalLoad(root .. "/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("MSUF_Suite_Options", P)
local combat, chatLoads, chatPaints, eventFrames = true, 0, 0, {}
local originalCreate, originalCombat, originalAddonLoad = CreateFrame, P.Combat, C_AddOns.LoadAddOn
P.Combat = function() return combat end
P.S.ChatStylePreviewFonts = nil
CreateFrame = function(...)
    local frame = originalCreate(...)
    eventFrames[#eventFrames + 1] = frame
    return frame
end
C_AddOns.LoadAddOn = function(addon)
    if addon ~= "MSUF_Suite_Chat" then return originalAddonLoad(addon) end
    chatLoads = chatLoads + 1
    assert(originalLoad(root .. "/MSUF_Suite_Chat/Shared.lua"))("MSUF_Suite_Chat", { NS = P.Suite, Suite = P.S })
    P.S.ChatStylePreviewFonts = function() chatPaints = chatPaints + 1 end
    P.S.ChatPreviewSnapshot = function() return false end
    P.S.ChatWatchPreview = function() end
    return true
end
local chatCtx = Build("suite_chat")
local parts, regen = chatCtx.chatPreview, nil
assert(parts and chatLoads == 0 and chatPaints == 0, "cold combat loaded or painted the Chat runtime")
for _, frame in ipairs(eventFrames) do
    local events = rawget(frame, "_events")
    if rawget(frame, "parent") == parts.sample and events and events.PLAYER_REGEN_ENABLED then regen = frame end
end
assert(regen and regen.scripts.OnEvent, "Chat preview has no visible post-combat retry event")
combat = false
regen.scripts.OnEvent(regen, "PLAYER_REGEN_ENABLED")
assert(chatLoads == 1 and chatPaints == 1, "cold-combat Chat preview never retried its runtime font painter")
for _ = 1, 100 do Refresh(chatCtx) end
assert(chatPaints == 1, "unchanged Chat preview repainted its fonts")
parts.sample:Hide()
regen.scripts.OnHide(regen)
assert(not next(regen._events), "hidden Chat preview retained its regen listener")
local chatConfig = P.S.Config("chat")
chatConfig.fontSize = chatConfig.fontSize + 1
Refresh(chatCtx)
assert(chatPaints == 1, "hidden Chat preview repainted its fonts")
parts.sample:Show()
regen.scripts.OnShow(regen)
assert(chatPaints == 2 and regen._events.PLAYER_REGEN_ENABLED, "visible Chat preview did not resume")
local batch = queuedTimers
queuedTimers = {}
for _, callback in ipairs(batch) do callback() end
assert(#queuedTimers == 0, "preview visibility replay polled while hidden")
assert(chatPaints == 2, "settled Chat preview replayed its native font painter")
C_Timer = originalTimer
CreateFrame, P.Combat, C_AddOns.LoadAddOn = originalCreate, originalCombat, originalAddonLoad
print("Preview quality: distinct meter targets, bank routing, useful items, reserved height, warm/hidden budgets and cold-combat Chat retry passed")
