C_SpellBook = { IsSpellKnown = function() return false end, GetNumSpellBookSkillLines = function() return 0 end }
C_CreatureInfo = { GetClassInfo = function(id) return { className = "Class " .. id } end }
LOCALIZED_CLASS_NAMES_MALE = {}
local root = assert(arg[1], "repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
securecallfunction = function(callback, ...) return callback(...) end
-- The client's table.wipe (Preview.lua uses it).
table.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
-- Offline contract for the cooldown manager options page
-- (MSUF_Suite_Options/Pages/CooldownManager*.lua): registration, setting
-- coverage through custom bar 1's template rules, selected-bar key mapping,
-- attach targets (bars plus the player and target frames, no loops), Frame
-- Basics (module-wide rules, bar choice, name, type and bar actions), list
-- edits (codec + one history entry per gesture, Undo for anything that
-- drops data), the spell picker, the per-spell popover (text rows of the
-- shared text contract, row help), the preview as spell editor (pooled icon
-- buttons over the runtime canvas, marks), combat refusal and teardown when
-- the page hides. Budgets: a settings write that cannot change the spell
-- tiles makes no runtime call for them; a repaint of the same preview writes
-- no layout; navigation buttons take no history snapshot; the only
-- per-frame work is a drag, cleared on release, hide and combat.
-- Menu2 is a stand-in modelled on suite_options_menu_contract.lua.

------------------------------------------------------------------ secrets
local SecretMT = {}
local function Raise(what) return function() error("secret value used: " .. what, 2) end end
for _, key in ipairs({ "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__concat", "__lt", "__le", "__eq", "__call", "__len" }) do
    SecretMT[key] = Raise(key)
end
SecretMT.__index = Raise("index"); SecretMT.__newindex = Raise("assignment"); SecretMT.__tostring = Raise("tostring")
local function Secret() return setmetatable({}, SecretMT) end
local function IsSecret(value) return getmetatable(value) == SecretMT end
issecretvalue = IsSecret
-- Both clients have UnitClass; the preview canvas reads the player's class.
UnitClass = function() return "Mage", "MAGE", 8 end
GetNumShapeshiftForms = function() return 0 end
C_ClassTalents = { GetActiveConfigID = function() return nil end }
C_Traits = {}

------------------------------------------------------------------ frames
local frames, shownFrames = {}, {}
local methods = {}
local WidgetMT = {}
local function Noop() end
WidgetMT.__index = function(_, key)
    local method = methods[key]
    if method then return method end
    -- WoW methods are PascalCase; plain fields stay nil like on real frames.
    if type(key) == "string" and key:find("^%u") then return Noop end
    return nil
end
local function Widget(kind, parent)
    local w = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, hooks = {}, events = {},
        text = "", width = 100, height = 20, enabled = true, alpha = 1, points = {} }, WidgetMT)
    frames[#frames + 1] = w
    shownFrames[w] = true
    if parent then
        parent.children = parent.children or {}
        parent.children[#parent.children + 1] = w
    end
    return w
end
local function Run(frame, script)
    if frame.scripts[script] then frame.scripts[script](frame) end
    if frame.hooks[script] then frame.hooks[script](frame) end
end
-- Native visibility is independent of Lua fields: the picker stores its
-- visible row count in .shown, which must not suppress native OnShow.
function methods:Show() if not shownFrames[self] then shownFrames[self], self.shown = true, true; Run(self, "OnShow") end end
function methods:Hide() if shownFrames[self] then shownFrames[self], self.shown = false, false; Run(self, "OnHide") end end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
function methods:IsShown() return shownFrames[self] end
function methods:IsVisible()
    local frame = self
    while frame do if not shownFrames[frame] then return false end; frame = frame.parent end
    return true
end
function methods:SetText(v) self.text = v end
function methods:GetText() return self.text end
function methods:SetTextColor(r, g, b) self.textColor = { r, g, b } end
function methods:SetWidth(v) self.width = v end
function methods:GetWidth() return self.width end
function methods:SetHeight(v) self.height = v end
function methods:GetHeight() return self.height end
function methods:SetSize(a, b) self.width, self.height = a, b end
function methods:GetSize() return self.width, self.height end
function methods:GetPoint(index) return unpack(self.points[index or 1] or {}) end
function methods:GetLeft() return self.left end
function methods:GetRight() return self.right end
function methods:GetTop() return self.top end
function methods:GetBottom() return self.bottom end
function methods:GetFrameStrata() return self.strata or "MEDIUM" end
function methods:SetFrameStrata(value) self.strata = value end
function methods:GetStringHeight() return 14 end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:GetScript(name) return self.scripts[name] end
function methods:HookScript(name, fn) self.hooks[name] = fn end
function methods:SetEnabled(v) self.enabled = v and true or false end
function methods:IsEnabled() return self.enabled end
function methods:SetAlpha(v) self.alpha = v end
function methods:GetAlpha() return self.alpha end
function methods:SetActive(v) self.active = v and true or false end
function methods:SetTexture(v) self.texture = v end
function methods:SetSnapToPixelGrid(enabled)
    self.snap, self.snapWrites = enabled, (self.snapWrites or 0) + 1
end
function methods:SetTexelSnappingBias(value) self.bias = value end
function methods:SetTexCoord(left, right, top, bottom)
    self.uvLeft, self.uvRight, self.uvTop, self.uvBottom = left, right, top, bottom
end
function methods:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function methods:SetDesaturated(v) self.desaturated = v and true or false end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:SetAllPoints(target) self.points = { { "ALL", target } } end
function methods:IsMouseOver() return self.mouseOver == true end
function methods:GetEffectiveScale() return 1 end
function methods:SetScale(v) self.scale = v end
function methods:GetScale() return self.scale end
function methods:GetCenter() return self.cx, self.cy end
function methods:GetFrameLevel() return self.level or 1 end
function methods:SetFrameLevel(v) self.level = v end
function methods:GetParent() return self.parent end
function methods:GetChildren() return unpack(self.children or {}) end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:EnableMouseWheel(value) self.mouseWheelEnabled = value == true end
function methods:ClearFocus() self.focus = false end
function methods:HasFocus() return self.focus == true end
function methods:SetVerticalScroll(v) self.scroll = v end
function methods:GetVerticalScroll() return self.scroll or 0 end
function methods:SetScrollChild(child) self.scrollChild = child end
function methods:GetVerticalScrollRange()
    return self.scrollChild and math.max(0, self.scrollChild:GetHeight() - self:GetHeight()) or 0
end
function methods:CreateTexture() return Widget("Texture", self) end
function methods:CreateFontString() return Widget("FontString", self) end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
local function Fire(frame, script, ...)
    local fn, hook = frame.scripts[script], frame.hooks[script]
    local result
    if fn then result = fn(frame, ...) end
    if hook then hook(frame, ...) end
    return result
end
-- A real click: press, release, then the click event.
local function Click(frame, button)
    Fire(frame, "OnMouseDown", button)
    Fire(frame, "OnMouseUp", button)
    return Fire(frame, "OnClick", button)
end
CreateFrame = function(kind, _, parent) return Widget(kind, parent) end
UIParent = Widget("Frame")

------------------------------------------------------------------ client stand-ins
local combat = false
InCombatLockdown = function() return combat end
-- Same-load history stamps use the client clock; this fixture never advances it.
GetTime = function() return 100 end
SlashCmdList = {}
IsLoggedIn = function() return false end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
-- No combinedBags setting: the Bags module stays unavailable in this fixture.
C_CVar = { GetCVar = function() return nil end }
C_EventUtils = { IsEventValid = function() return true end }
LoggingCombat = function() return false end
GetInstanceInfo = function() return "outside", "none", 0 end
GetLocale = function() return "enUS" end
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
GameFontHighlightSmall = {}
SecureHandlerSetFrameRef, RegisterStateDriver = function() end, function() end
C_DamageMeter = { GetCombatSessionFromType = function() end }
Enum = { DamageMeterType = { DamageDone = 0 }, ItemClass = { Consumable = 0 }, ItemConsumableSubclass = { Potion = 1 } }
Minimap = { SetMaskTexture = function() end }
C_CooldownViewer = { GetCooldownViewerCategorySet = function() return {} end, GetCooldownViewerCooldownInfo = function() end }
local SPELLS = { [133] = { "Fireball", 1001 }, [1459] = { "Arcane Intellect", 1002 }, [122] = { "Frost Nova", 1004 },
    [10060] = { "Power Infusion", 1010 }, [29166] = { "Innervate", 1011 },
    [1236616] = { "Light's Potential", 1012 }, [1236994] = { "Potion of Recklessness", 1013 },
    [382440] = { "Shifting Power", 1006 } }
C_Spell = {
    GetSpellCooldownDuration = function() end,
    GetSpellName = function(id) return SPELLS[id] and SPELLS[id][1] or nil end,
    GetSpellTexture = function(id) return SPELLS[id] and SPELLS[id][2] or nil end,
    GetSpellIDForSpellIdentifier = function(text) for id, spell in pairs(SPELLS) do if spell[1] == text then return id end end end,
}
local potionBags, potionItems, potionRequests = {}, {}, {}
local potionScans = 0
NUM_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function(bag)
        potionScans = potionScans + 1
        return potionBags[bag] and #potionBags[bag] or 0
    end,
    GetContainerItemID = function(bag, slot) return potionBags[bag] and potionBags[bag][slot] end,
}
C_Item = {
    GetItemNameByID = function(id)
        local item = potionItems[id]
        if item then return item.cached and item.name or nil end
        return id == 5512 and "Healthstone" or id == 9001 and "Trinket of Tests" or nil
    end,
    GetItemIconByID = function(id) return id == 5512 and 2001 or nil end,
    GetItemInfoInstant = function(id)
        local item = potionItems[id]
        if item then return id, "Consumable", "Potion", "", 2002, item.class or 0, item.subclass or 1 end
    end,
    GetItemSpell = function(id)
        local item = potionItems[id]
        if item and item.cached then return item.name, item.spell end
    end,
    IsItemDataCachedByID = function(id) return not potionItems[id] or potionItems[id].cached end,
    RequestLoadItemDataByID = function(id) potionRequests[id] = (potionRequests[id] or 0) + 1 end,
}
GetInventoryItemTexture = function(_, slot) return slot == 13 and 3001 or nil end
-- No totem slots unless a test gives some (the picker's Totems section).
GetNumTotemSlots = function() return 0 end
GetInventoryItemID = function(_, slot) return slot == 13 and 9001 or nil end
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function(index) return ({ 62, 63, 64 })[index], ({ "Arcane", "Fire", "Frost" })[index] end,
}
GetNumSpecializations = function() return 3 end

C_SpecializationInfo.GetNumSpecializationsForClassID = function(classID) return (classID == 8 or classID == 9) and 3 or 0 end
GetSpecializationInfoForClassID = function(classID, index)
    local ids = classID == 8 and {62,63,64} or classID == 9 and {265,266,267} or {}
    return ids[index], ids[index] and ("Spec " .. ids[index])
end

local cursorX, cursorY = 100, 100
GetCursorPosition = function() return cursorX, cursorY end
-- No modifier key is down unless a step says so.
local function NoKey() return false end
IsShiftKeyDown, IsControlKeyDown, IsAltKeyDown = NoKey, NoKey, NoKey
function IsModifierKeyDown() return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() end
local tooltip = { shown = false }
function tooltip:SetOwner(owner) self.owner = owner end
-- Every line of the open tooltip; one table, refilled (hovers allocate nothing).
tooltip.lines = {}
function tooltip:SetText(text)
    self.text = text
    for i = #self.lines, 1, -1 do self.lines[i] = nil end
end
function tooltip:AddLine(text)
    self.line = text
    self.lines[#self.lines + 1] = text
end
function tooltip:Show() self.shown = true end
function tooltip:IsOwned(owner) return self.owner == owner end
function tooltip:Hide() self.shown = false end
GameTooltip = tooltip
local toggledBlizzard = 0
CooldownViewerSettings = { TogglePanel = function() toggledBlizzard = toggledBlizzard + 1 end }
local soundNames = { "Boom", "Bell", "Chime" }
-- Blizzard's Cooldown Manager sound list (Blizzard_CooldownViewer), read only:
-- any write from the page fails. Category 1 has a global string, 6 a plain
-- enum name, 9 neither; broken rows are skipped.
Enum.CooldownViewerSoundCategory = { Animals = 1, War2 = 6 }
COOLDOWN_VIEWER_SETTINGS_SOUND_ALERT_CATEGORY_ANIMALS = "Animal sounds"
local function ReadOnly(tbl)
    return setmetatable(tbl, { __newindex = function() error("Blizzard's sound data was written", 2) end })
end
local blizzardSounds = {
    [1] = { { soundEnum = 1, soundKitID = 316401, text = "Cat" }, { soundEnum = 2, soundKitID = 316406, text = "Chicken" } },
    [6] = { { soundEnum = 3, soundKitID = 316731, text = "Abstract Whoosh Écho" }, { soundEnum = 4, soundKitID = 0, text = "Broken" },
        "junk" },
    [9] = { { soundEnum = 5, soundKitID = 353392 } },
}
for _, rows in pairs(blizzardSounds) do
    for _, row in ipairs(rows) do if type(row) == "table" then ReadOnly(row) end end
    ReadOnly(rows)
end
CooldownViewerSoundData = ReadOnly(blizzardSounds)
LibStub = { GetLibrary = function(_, name)
    if name ~= "LibSharedMedia-3.0" then return nil end
    return { List = function() return soundNames end, Fetch = function(_, _, key) return "Sounds\\" .. key end }
end }
-- MSUF's compact codec, kept as an in-memory store.
local store = {}
MSUF_EncodeCompactTable = function(tbl, prefix) store[#store + 1] = tbl; return prefix .. ":" .. #store end
MSUF_TryDecodeCompactString = function(text) local n = tonumber(text:match("^MSUF3:(%d+)$")); return n and store[n] or nil end

local runtimeLoads = 0
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true, MSUF_Suite_Options = true }
local InstallRuntime
UnitGUID = function() return "Player-Test" end
C_AddOns = {
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return name ~= "MapkoSkin" end,
    GetAddOnEnableState = function() return 2 end,
    LoadAddOn = function(name)
        if name == "MSUF_Suite_CooldownManager" then
            runtimeLoads = runtimeLoads + 1
            loaded[name] = true
            InstallRuntime()
            return true
        end
        return false, "MISSING"
    end,
}
local L = setmetatable({}, { __index = function(_, k) return k end })
MSUF_NS = { L = L, GetEffectiveLocale = function() return "enUS" end }

------------------------------------------------------------------ Menu2 stand-in
local M, W, T = {}, {}, {}
MSUF2 = M
M.Widgets, M.Theme = W, T
T.ApplyMenuFont = function(label, _, role) label.fontRole = role end
T.StyleFontString = function(label, _, _, role) label.fontRole = role end
T.SkinSuccessButton = function(button) button.role = "success" end
T.ApplyButtonRole = function(button, role) button.role = role end
M.frame = Widget("Frame")
local historyProvider, historyWrites, historyDepth = nil, 0, 0
M.RegisterHistoryProvider = function(_, capture, restore) historyProvider = { capture = capture, restore = restore }; return true end
-- Nested captures fold into the outer one, as Menu2's RunWithHistory does.
M.RunWithHistory = function(_, _, fn)
    if combat then return false end
    if historyDepth > 0 then return fn() end
    historyDepth = historyDepth + 1
    historyWrites = historyWrites + 1
    local result = fn()
    historyDepth = historyDepth - 1
    return result
end
local tasks = {}
local function PendingTasks() local n = 0; for _ in pairs(tasks) do n = n + 1 end; return n end
M.MenuTimer = { After = function(_, fn)
    if combat then return nil end
    local task = { fn = fn }
    function task:Cancel() tasks[self] = nil end
    tasks[task] = true
    return task
end }
M.ShouldExpandFixedPreview = function() return true end
M.pages = {}
M.Tr = function(text) return L[text] end
M.CreateMenuPopupPanel = function(parent) return Widget("Popup", parent) end
M.AddTooltip = function(widget, title, text)
    widget:HookScript("OnEnter", function(self)
        tooltip:SetOwner(self)
        tooltip:SetText(title)
        tooltip:AddLine(text)
        tooltip:Show()
    end)
    widget:HookScript("OnLeave", function() tooltip:Hide() end)
end
T.colors = { muted = { 0.5, 0.5, 0.5 }, text = { 1, 1, 1 }, dim = { 0.4, 0.4, 0.4 }, accent = { 0.2, 0.6, 1 } }
T.navIconGrid = { home = { 0, 0 }, gameplay = { 7, 1 } }
T.navIconColors = { home = { 1 }, gameplay = { 2 }, profiles = { 3 } }
T.Font = function(parent, _, text) local fs = Widget("FontString", parent); fs.text = text; return fs end
T.Button = function(parent, text, width, height) local b = Widget("Button", parent); b.text, b.width, b.height = text, width, height; return b end
T.Panel = function(parent) return Widget("Panel", parent) end
T.CenterButtonLabel = function() end
T.MeasureButtonWidth = function() return 90 end
M.navItems = {
    { key = "home", label = "Dashboard" },
    { title = "Features", id = "features" }, { key = "gameplay", label = "Gameplay", group = "features" },
    { key = "profiles", label = "Profiles", group = "features" },
}
M.navPrimaryForKey = { home = "home" }
M.ALIASES = {}
M.GlobalPage = { FontValues = function() return { { value = "Expressway", text = "Expressway" } } end }
M.StatusBarTextureItems = function(follow) return { { value = "", text = follow }, { value = "Flat", text = "Flat" } } end
M.RegisterPage = function(key, spec) M.pages[key] = spec end
M.ControlMeta = function(page, _, path, classification, exact)
    local meta = { controlId = "menu2." .. page .. "." .. path, classification = classification }
    for k, v in pairs(exact or {}) do meta[k] = v end
    return meta
end
local registered = {}
M.RegisterControlMetadata = function(widget, meta) if meta and meta.controlId then registered[meta.controlId] = widget end end
local current
-- Menu2 switches the shown page between its cached editor and off card.
M.RebuildPageKeepingScroll = function(key)
    assert(current and key == current.key and key == M.activeKey and M.frame:IsShown(), "rebuilt the wrong menu page")
    local view = M.pages[key].variantKey(key)
    assert(not combat and view ~= current.moduleView, "unexpected rebuild of the active module view")
    current.moduleView = view
    return true
end
M.TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end
M.RequestRefresh = function() if current then for _, fn in ipairs(current.refreshers) do fn() end end end
local function Bind(ctx, widget, get, set, meta, label)
    widget.get, widget.set, widget.meta, widget.label = get, set, meta, label
    ctx.widgets[#ctx.widgets + 1] = widget
    return widget
end
M.BindSwitchAt = function(ctx, parent, label, x, y, w, get, set, meta) return Bind(ctx, Widget("Switch", parent), get, set, meta, label) end
M.BindBoolWidget = function(ctx, widget, get, set, meta) return Bind(ctx, widget, get, set, meta, widget.label) end
M.BindDropdownAt = function(ctx, parent, label, x, y, values, w, get, set, meta)
    local widget = Bind(ctx, Widget("Dropdown", parent), get, set, meta, label)
    widget.values = values
    return widget
end
M.BindTextInputAt = function(ctx, parent, label, x, y, w, get, set, blur, meta) return Bind(ctx, Widget("EditBox", parent), get, set, meta, label) end
M.BindDropdownWidget = function(ctx, widget, get, set, meta) return Bind(ctx, widget, get, set, meta, widget.label) end
local lastDropdown, dropdownClosed = nil, 0
W.OpenDropdown = function(owner, values, currentValue, onSelect)
    lastDropdown = { owner = owner, values = values, current = currentValue, onSelect = onSelect }
    return true
end
W.CloseDropdown = function() dropdownClosed = dropdownClosed + 1 end
local focused
W.FocusCollapsibleSection = function(section) focused = section.sectionId; return true end
W.Dropdown = function(parent, label) local d = Widget("Dropdown", parent); d.label = label; return d end
W.MoveWidget = function() end
W.SectionSwitch = function(section, label, displayLabel)
    local w = Widget("Switch", section)
    w.label, w.displayLabel, section.headerSwitch = label, displayLabel, w
    return w
end
W.AttachContextColorShortcut = function(section, opts)
    local shortcut = { options = opts }
    section.colorShortcut = shortcut
    return shortcut
end
W.SetControlEnabled = function(widget, enabled) widget.enabled = enabled and true or false end
W.SettingsRows = function(ctx, parent, spec)
    local controls, y = {}, spec.y
    for _, row in ipairs(spec.rows) do
        local widget = Bind(ctx, Widget(row.kind, parent), row.get, row.set, row, row.label)
        widget.rowKind, widget.row = row.kind, row
        controls[row.id] = widget
        y = y - 40
    end
    return { controls = controls, bottomY = y }
end
W.PageBuilder = function(ctx)
    local b = { width = ctx.width, y = -12 }
    function b:Header() ctx.headers = (ctx.headers or 0) + 1 end
    function b:CollapsibleSection(id, title, _, open)
        local body = Widget("Section")
        body.sectionId, body.title, body.defaultOpen = id, title, open == true
        body._msuf2Width = ctx.width
        body._msuf2CollapsibleEntry = { label = Widget("FontString", body) }
        ctx.sections[#ctx.sections + 1] = body
        ctx.pageItems[#ctx.pageItems + 1] = id
        return body
    end
    function b:FinishSection(body) body.finished = (body.finished or 0) + 1 end
    return b
end
W.FixedPreviewSection = function(ctx)
    local section, toolbar, record = Widget("FixedPreview", M.frame), Widget("Toolbar"), {}
    section._msuf2Width = ctx.width
    ctx.fixedPreview = { section = section, toolbar = toolbar, record = record }
    ctx.pageItems[#ctx.pageItems + 1] = "fixed-preview"
    return section, toolbar, record
end
W.AttachFixedPreviewExpander = function(section, toolbar, box, opts)
    local expander = { box = box, opts = opts }
    expander.button = Widget("Button", toolbar)
    expander.button:SetSize(88, 20)
    expander.button:SetPoint("RIGHT", toolbar, "RIGHT", -12, 0)
    function expander:Open()
        self.expanded = true
        self.button:SetWidth(130)
        box:ApplyCompactPreviewPresentation(false)
        return true
    end
    function expander:Close()
        self.expanded = false
        self.button:SetWidth(88)
        box:ApplyCompactPreviewPresentation(true)
        return true
    end
    section.expander = expander
    return expander
end

------------------------------------------------------------------ suite core
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
-- The client's securecallfunction (Platform.lua's Dispatch): errors raise here.
securecallfunction = function(fn, ...) return fn(...) end
local NS = {}
local files = Support.TocFiles(root, "MSUF_Suite", "Mainline")
local listed = false
for _, file in ipairs(files) do if file == "Core/Catalog/CooldownManager.lua" then listed = true end end
local catalogFile = assert(io.open(root .. "/MSUF_Suite/Core/SuiteCatalog.lua", "rb"))
local integrated = catalogFile:read("*a"):find("cooldownManager%s*=") ~= nil
catalogFile:close()
for _, file in ipairs(files) do
    if file == "Core/Suite.lua" and not listed then
        -- Until the integrator lists the module, register it the way
        -- Build.Module does with its moduleAddons entry.
        local B = NS.CatalogBuild
        local original = B.Module
        if not integrated then
            B.Module = function(id, spec)
                if id ~= "cooldownManager" then return original(id, spec) end
                spec.id, spec.addon, spec.controls, spec.rules = id, "MSUF_Suite_CooldownManager", {}, {}
                spec.conflicts = spec.conflicts or {}
                NS.SuiteCatalog[id] = spec
                NS.SuiteOrder[#NS.SuiteOrder + 1] = id
                B.Add(id, B.Bool("enabled", "Enable module", true))
                return spec
            end
        end
        assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/CooldownManager.lua"))("MSUF_Suite", NS)
        assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/CooldownManagerData.lua"))("MSUF_Suite", NS)
        B.Module = original
    end
    if file:match("%.lua$") then assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", NS) end
end
local Suite = assert(MSUFSuite)
local S = Suite.Suite
local CDM = assert(Suite.CDM, "cooldown manager catalog missing")
-- The shared text contract: per bar cdText, stackText ("Show charges and
-- stacks") and textTop ("Text on top": Stacks, Countdown) on every bar kind;
-- per spell timeText, stackText and textTop stored as 1..3.
for _, slot in ipairs(CDM.SLOTS) do
    local k = CDM.KEYS[slot.key]
    assert(k.cdText and k.stackText and k.textTop, "the text rules must reach every bar kind: " .. slot.key)
end
local textTopRule = Suite.SuiteCatalog.cooldownManager.rules[CDM.KEYS.c1.textTop]
assert(textTopRule.label == "Text on top" and textTopRule.default == 1 and textTopRule.choices[1] == "Stacks"
    and textTopRule.choices[2] == "Countdown", "Text on top rule")
for _, field in ipairs({ "timeText", "stackText", "textTop" }) do
    local valid = CDM.SPELL_FIELDS[field]
    assert(valid and not valid(0) and valid(1) and valid(3) and not valid(4), "spell text field " .. field)
end
local ID = "cooldownManager"
Suite.Database.Initialize(nil)
S.Start()
local function Config() return S.Config(ID) end
assert(S.Availability(ID), "cooldown manager must be available in this harness")

-- Count list encodes to prove every gesture goes through the catalog codec.
local encodes = 0
local encodeLists = CDM.Codec.EncodeLists
CDM.Codec.EncodeLists = function(...) encodes = encodes + 1; return encodeLists(...) end

------------------------------------------------------------------ runtime stand-in
-- units: what "Automatic" resolved an entry's buff to (optional runtime field).
local runtime = { played = {}, released = 0, specID = 62, units = {}, moved = {} }
local CATALOG_ORDER = { "b1", "b2", "b3", "b4", "b5", "b6", "b10", "b11", "b20", "b30", "b40" }
-- Rows carry their spell IDs where the runtime knows them (b1 has none, so
-- both shapes are covered).
-- hasAura: a cooldown that tracks a buff (its stacks show on the icon).
local CATALOG = {
    b1 = { name = "Fireball", texture = 101, family = 1, known = true, hasAura = true },
    b2 = { name = "Frostbolt", texture = 102, family = 1, known = true },
    b3 = { name = "Arcane Blast", texture = 103, family = 1, known = false },
    b4 = { name = "Frost Nova", texture = 104, family = 1, known = true, spell = 122 },
    b5 = { name = "Blink", texture = Secret(), family = 1, known = true },
    b6 = { name = Secret(), texture = 106, family = 1, known = Secret() },
    b10 = { name = "Arcane Intellect", texture = 110, family = 2, known = true, spell = 1459 },
    b11 = { name = "Ice Barrier", texture = 111, family = 2, known = true },
    b20 = { name = "Clearcasting", texture = 120, family = 2, known = true },
    b30 = { name = "Berserking", texture = 130, family = 1, known = true },
    b40 = { name = "Shifting Power", texture = 140, family = 1, known = false, spell = 999, override = 382440,
        tooltip = 455110 },
}
local HOME = { ess = { "b1", "b2", "b3" }, uti = { "b4", "b5", "b6" }, buf = { "b10", "b11" }, bar = { "b20" }, ext = { "b30" } }
-- Resolution rules of BUILD_SPEC section 3 for specialization 62.
local function Resolve()
    local lists = CDM.Codec.DecodeLists(Config().listsData)
    local explicit, hidden = lists.specs[runtime.specID] or {}, lists.hidden[runtime.specID] or {}
    local claimed, plans = {}, {}
    for _, info in ipairs(CDM.SLOTS) do
        for _, key in ipairs(explicit[info.key] or {}) do if claimed[key] == nil then claimed[key] = info.key end end
    end
    for _, info in ipairs(CDM.SLOTS) do
        local slot, out, seen = info.key, {}, {}
        local kind = info.custom and Config()[slot .. "_kind"] or info.kind
        local family = kind == 1 and 1 or 2
        local cap, placed = Config()[slot .. "_maxIcons"] or 0, 0
        local function Add(key)
            local record = CATALOG[key]
            local entryFamily = record and record.family or (CDM.IsAuraKey(key) and 2 or 1)
            if seen[key] or entryFamily ~= family then return end
            seen[key] = true
            local capped = family == 1 and cap > 0 and placed >= cap
            if family == 1 and (not record or record.known ~= false) then placed = placed + 1 end
            out[#out + 1] = { key = key, name = record and record.name or key, texture = record and record.texture,
                known = not record or record.known, family = entryFamily, hidden = capped or key == "b2",
                hiddenBy = capped and "cap" or key == "b2" and "ready" or nil, hasAura = record and record.hasAura, unit = runtime.units[key],
                movedTo = runtime.moved[key] }
        end
        for _, key in ipairs(explicit[slot] or {}) do if claimed[key] == slot then Add(key) end end
        if not info.custom then
            for _, key in ipairs(HOME[slot] or {}) do
                if not hidden[key] and (claimed[key] == nil or claimed[key] == slot) then Add(key) end
            end
        end
        plans[slot] = out
    end
    return plans
end
local function Keys(slot)
    local out = {}
    for _, entry in ipairs(Resolve()[slot]) do out[#out + 1] = entry.key end
    return table.concat(out, ",")
end
InstallRuntime = function()
    S.CooldownManagerBarEntries = function(slot) return Resolve()[slot] end
    S.CooldownManagerCatalogEntries = function(family)
        local where = {}
        for slot, list in pairs(Resolve()) do for _, entry in ipairs(list) do where[entry.key] = slot end end
        local out = {}
        for _, key in ipairs(CATALOG_ORDER) do
            local record = CATALOG[key]
            if record.family == family then
                out[#out + 1] = { key = key, name = record.name, texture = record.texture, known = record.known, category = 0,
                    slot = where[key], spell = record.spell, override = record.override, tooltip = record.tooltip }
            end
        end
        -- Like Catalog.List, cooldown rows end with the two trinket slots.
        if family == 1 then
            out[#out + 1] = { key = "e13", name = "Trinket of Tests", texture = 3001, known = true, slot = where.e13 }
            out[#out + 1] = { key = "e14", name = "Trinket 2", known = false, slot = where.e14 }
        end
        return out
    end
    -- Like Preview.lua's canvas: per drawn item its region (icon, or row for
    -- buff bars), entry key (false for a sample) and dim flag, capped by
    -- the bar's icon limit; regions are pooled.
    local function LayoutView(slot)
        local cfg, keys = Config(), CDM.KEYS[slot]
        return { centerFirst = cfg[keys.centerFirst], align = cfg[keys.align], perRow = cfg[keys.perRow], grow = cfg[keys.grow],
            laterPerRow = cfg[keys.laterPerRow], vertical = cfg[keys.vertical], cooldownDuration = cfg[keys.cooldownDuration] }
    end
    S.CooldownManagerRenderPreview = function(parent, slot, w, h)
        runtime.rendered = { parent = parent, slot = slot, w = w, h = h }
        local frame = runtime.frame or Widget("Frame", parent)
        runtime.frame = frame
        frame.icons, frame.rows, frame.keys, frame.dim = frame.icons or {}, frame.rows or {}, frame.keys or {}, frame.dim or {}
        local info = CDM.SLOTS[CDM.SLOT_INDEX[slot]]
        local kind = info.custom and Config()[slot .. "_kind"] or info.kind
        local n = 0
        for i, entry in ipairs(Resolve()[slot]) do
            n = i
            frame.keys[i], frame.dim[i] = entry.key, entry.known == false
        end
        if n == 0 then
            for i = 1, 3 do frame.keys[i], frame.dim[i] = false, true end
            n = 3
        end
        for i = #frame.keys, n + 1, -1 do frame.keys[i], frame.dim[i] = nil, nil end
        -- The menu canvas includes entries beyond the live icon cap.
        local count = n
        frame.items = kind == 3 and frame.rows or frame.icons
        for i = 1, count do frame.items[i] = frame.items[i] or Widget(kind == 3 and "Row" or "Icon", frame) end
        frame.count, frame.kind, frame.layoutView = count, kind, LayoutView(slot)
        frame.reflowing = runtime.reflowCanvas and runtime.simulate and kind == CDM.KIND.AURA_ICON
        return frame
    end
    S.CooldownManagerReleasePreview = function() runtime.released = runtime.released + 1 end
    -- Like the runtime: refused while the module is off or in combat; the
    -- answer is the state that now applies.
    S.CooldownManagerSimulate = function(on)
        runtime.simulate = on == true and not runtime.refuse and not combat
        return runtime.simulate
    end
    runtime.hud = {}
    for _, slot in ipairs({ "ess", "buf", "c6", "uti" }) do
        local anchor = Widget("Frame", UIParent)
        local icon = Widget("Icon", anchor)
        local key = slot == "ess" and "b1" or slot == "buf" and "b10" or slot == "uti" and "b4" or false
        runtime.hud[slot] = { anchor = anchor, icon = icon, key = key }
    end
    S.CooldownManagerEditorBar = function(slot, out)
        local hud = runtime.hud[slot]
        if not (hud and runtime.previewOn and Config()[slot .. "_on"]) then return false end
        out.anchor, out.count, out.kind = hud.anchor, hud.count or 1, (slot == "ess" or slot == "uti") and 1 or 2
        out.layoutView = LayoutView(slot)
        local spell = hud.key and CATALOG[hud.key]
        out.items[1], out.keys[1] = hud.icon, hud.key
        out.tiles[1] = spell and { key = hud.key, name = spell.name, family = spell.family, texture = spell.texture } or nil
        return true
    end
    S.CooldownManagerSetPreview = function(on, select, editor)
        if on and (runtime.inactive or combat) then return false end
        local previous = runtime.editor
        runtime.previewOn, runtime.editor = on == true, on and editor or nil
        if previous ~= runtime.editor then
            if previous then previous(false) end
            if runtime.editor then runtime.editor(true) end
        end
        return true
    end
    S.CooldownManagerSpec = function() return runtime.specID, "Arcane", 135932 end
    S.CooldownManagerBlizzardSnapshot = function()
        return { ess={"b2","b1"},uti={"b4"},buf={"b10"},bar={},ext={"b30"} }
    end
    S.CooldownManagerStatus = function() return "Blizzard's bars are off." end
    S.CooldownManagerPlaySound = function(value) runtime.played[#runtime.played + 1] = value end
    S.CooldownManagerConvertGrow = function(slot, grow) runtime.grow = slot; return { [slot .. "_grow"] = grow, [slot .. "_y"] = -123 } end
    S.CooldownManagerConvertVertical = function(slot, vertical) runtime.vertical = slot; return { [slot .. "_vertical"] = vertical, [slot .. "_x"] = 17 } end
end

------------------------------------------------------------------ options addon
-- Page files run in an environment that refuses global writes.
local globalsBefore = {}
for key in pairs(_G) do globalsBefore[key] = true end
-- This focused world loads its complete editor list below.
local P = { LoadEditors = function() return true end }
local strict = setmetatable({}, { __index = _G, __newindex = function(_, key) error("options page wrote global " .. tostring(key), 2) end })
for _, file in ipairs({ "Menu/Bridge.lua", "Menu/StepLabels.lua", "Menu/DropdownPreview.lua", "Menu/MediaValues.lua", "Menu/Controls.lua",
    "Menu/Colors.lua", "Menu/PreviewClasses.lua", "Menu/PreviewInteraction.lua", "Menu/SectionActions.lua", "Menu/Workspace.lua",
    "Pages/DataTexts/DataTextsWorkspace.lua",
    "Pages/CooldownManager/CooldownManagerData.lua", "Pages/CooldownManager/CooldownManagerLists.lua", "Pages/CooldownManager/CooldownManagerTarget.lua",
    "Pages/CooldownManager/CooldownManagerBars.lua", "Pages/CooldownManager/CooldownManagerFrames.lua", "Pages/CooldownManager/CooldownManagerSections.lua", "Pages/CooldownManager/CooldownManagerWidgets.lua",
    "Pages/CooldownManager/CooldownManagerPlaces.lua", "Pages/CooldownManager/CooldownManagerPickerStock.lua", "Pages/CooldownManager/CooldownManagerPicker.lua",
    "Pages/CooldownManager/CooldownManagerSounds.lua", "Pages/CooldownManager/CooldownManagerTools.lua", "Pages/CooldownManager/CooldownManagerSamples.lua", "Pages/CooldownManager/CooldownManagerPopoverFields.lua",
    "Pages/CooldownManager/CooldownManagerPopoverInputs.lua", "Pages/CooldownManager/CooldownManagerPopover.lua",
    "Pages/CooldownManager/CooldownManagerMultiDot.lua",
    "Pages/CooldownManager/CooldownManagerPreviewIcons.lua", "Pages/CooldownManager/CooldownManagerScreen.lua", "Pages/CooldownManager/CooldownManagerPreview.lua", "Pages/CooldownManager/CooldownManagerOverrides.lua", "Pages/CooldownManager/CooldownManagerInspection.lua", "Pages/CooldownManager/CooldownManager.lua",
    "Pages/Appearance/AppearanceKit.lua", "Pages/Appearance/Appearance.lua", "Pages/Gameplay.lua", "Pages/Nameplates/NameplateBarTextures.lua", "Pages/Nameplates/NameplateBarsHostScope.lua", "Pages/Nameplates/NameplateFonts.lua", "Pages/QualityOfLife/QualityOfLifeOwners.lua", "Menu/OutlineOverview.lua", "Menu/ModuleSwitch.lua", "Menu/Register.lua" }) do
    local chunk = assert(loadfile(root .. "/MSUF_Suite_Options/" .. file))
    if file:find("CooldownManager", 1, true) then setfenv(chunk, strict) end
    chunk("MSUF_Suite_Options", P)
end
local Page = assert(P.CDMPage, "page state missing")
do
    local hero = { key = "glowHero", menu = { { value = 0 } } }
    local talents, traits, forever = C_ClassTalents, C_Traits, Suite.Client.isForever
    Suite.Client.isForever = false
    assert(not Page.DynamicChoices(hero), "no active configuration must hide hero choices")
    local reads, api = 0, {
        GetActiveConfigID = function() return 7 end,
        GetHeroTalentSpecsForClassSpec = function(config) assert(config == 7) return { 99 } end,
    }
    C_ClassTalents = setmetatable({}, { __index = function(_, key) reads = reads + 1 return api[key] end })
    C_Traits = { GetSubTreeInfo = function(config, id) assert(config == 7 and id == 99) return { name = "Fire" } end }
    Suite.Client.isForever = true
    assert(not Page.DynamicChoices(hero) and reads == 0, "Forever queried Retail hero talents")
    assert(not Page.DynamicChoices({ key = "formRule", menu = { {} } }), "unexpected form for a mage")
    Suite.Client.isForever = false
    assert(Page.DynamicChoices(hero) and hero.menu[2].value == 99 and hero.menu[2].text == "Fire")
    assert(reads == 2, "hero choices must read each native query only once")
    C_ClassTalents, C_Traits, Suite.Client.isForever = talents, traits, forever
end
do
    local owner, other = Widget("Button"), Widget("Button")
    GameTooltip = Secret()
    Page.ShowTip(owner, "Secret")
    Page.HideTip(owner)
    assert(not owner.hooks.OnHide, "secret tooltip installed an owner hook")
    GameTooltip = tooltip
    local isOwned = tooltip.IsOwned
    tooltip.IsOwned = function() error("queried ownership of a restricted tooltip") end
    tooltip.IsForbidden = function() return true end
    Page.ShowTip(owner, "Forbidden")
    Page.HideTip(owner)
    assert(not tooltip.shown and not tooltip.owner and not owner.hooks.OnHide, "forbidden tooltip was opened or hooked")
    tooltip.IsForbidden = Secret
    Page.ShowTip(owner, "Unknown restriction")
    Page.HideTip(owner)
    assert(not tooltip.shown and not tooltip.owner and not owner.hooks.OnHide, "secret restriction was ignored")
    tooltip.IsForbidden, tooltip.IsOwned = nil, isOwned
    Page.ShowTip(owner, "Owned")
    assert(tooltip.shown and tooltip.owner == owner and owner.hooks.OnHide == Suite.Safety.HideOwnedTooltip
        and Page.HideTip == owner.hooks.OnHide, "tooltip exits must use the shared ownership check directly")
    tooltip.IsOwned = Secret
    Page.HideTip(owner)
    assert(tooltip.shown, "secret ownership allowed the tooltip to close")
    tooltip.IsOwned = isOwned
    Page.ShowTip(other, "Transferred")
    Page.HideTip(owner)
    Fire(owner, "OnHide")
    assert(tooltip.shown and tooltip.owner == other, "former owner closed the transferred tooltip")
    Fire(other, "OnHide")
    assert(not tooltip.shown, "hidden owner kept its tooltip")
    Page.ShowTip(owner, "Reused")
    Page.HideTip(owner)
    assert(not tooltip.shown, "leaving the current owner kept its tooltip")
end
do
    local query = Page.Query({ GetText = function() return "  цЕЛЬ été  " end })
    assert(Page.SearchText("Цель ÉTÉ", "s1", 42):find(query, 1, true), "localized spell name missing")
end
local PAGE = "suite_cooldownManager"
-- Questions (N10) answer Yes at once; their texts and buttons stay for the checks below.
local questions = {}
P.Confirm = function(_, text, accept, acceptLabel, cancelLabel)
    questions[#questions + 1] = text
    questions.buttons = { acceptLabel, cancelLabel }
    accept()
end
-- The last question named its action on the accept button and offered Cancel.
local function Asked(verb)
    local last = questions.buttons
    return last and last[1] == verb and last[2] == "Cancel"
end

-- The action preview can appear before the optional renderer loads.
-- Only a renderer that painted this sample may be asked to release it.
do
    local previous, renderer = Page.popover, P.S.CooldownManagerPreviewAction
    local pop = { key = "test", slot = "ess", texture = 123, entryName = "Test" }
    local options = { actionUsableGlow = true }
    local owner = CreateFrame("Frame", nil, UIParent)
    owner:SetWidth(300)
    Page.popover, P.S.CooldownManagerPreviewAction = pop, nil
    Page.ActionSample(pop, owner, 0, options, "actionUsableGlow")
    local button, painted, cleared = assert(pop.actionSample), 0, 0
    P.S.CooldownManagerPreviewAction = function(icon, slot, fields)
        assert(icon == button.icon)
        if fields then
            assert(slot == pop.slot and fields == options)
            painted = painted + 1
        else
            cleared = cleared + 1
        end
    end
    button:Hide()
    assert(cleared == 0, "renderer loaded later was asked to clear an unpainted sample")
    button:Show()
    assert(painted == 1, "newly loaded renderer missed the next show")
    button:Hide()
    button:Hide()
    assert(cleared == 1, "a painted sample must be released once")
    Page.popover, P.S.CooldownManagerPreviewAction = previous, renderer
end

-- Registration, navigation icon and aliases.
local spec = assert(M.pages[PAGE], "page not registered")
assert(spec.title == "Cooldown Manager" and type(spec.build) == "function")
local icon = T.navIconGrid[PAGE]
assert(icon and icon[1] == 1 and icon[2] == 1, "navigation icon missing")
for _, page in ipairs(P.pages) do
    if page.key ~= PAGE and page.icon then
        assert(page.icon[1] ~= icon[1] or page.icon[2] ~= icon[2], "navigation icon shared with " .. page.key)
    end
end
for _, alias in ipairs({ "cdm", "cooldowns", "cooldown manager", "buff bars", "ccm" }) do
    assert(M.ALIASES[alias] == PAGE, "alias missing: " .. alias)
end
assert(historyProvider and P.historyRegistered, "suite history provider not registered")

------------------------------------------------------------------ build and activation
local ctx = { key = PAGE, width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
current = ctx
spec.build(ctx)
assert(ctx.pageItems[1] == "fixed-preview", "the docked preview must be the first page item")
assert(ctx.sections[1].sectionId == PAGE .. "_cooldownManager_module" and ctx.sections[1].headerSwitch, "module card must follow the preview")
-- Navigation clicks never take Menu2's full settings snapshot. Basics
-- is one block with module actions, the rules for every bar, then the
-- bar choice (selector, + Add bar, Bar actions, name and type) and the
-- selected bar's summary.
local cardButtons = 0
for _, child in ipairs(ctx.sections[1].children or {}) do
    if child.kind == "Button" then
        cardButtons = cardButtons + 1
        assert(child._msuf2SkipHistoryCheckpoint, "module card action takes a history snapshot: " .. tostring(child.text))
    end
end
assert(cardButtons == 6 and registered["menu2." .. PAGE .. ".cooldownManager.editor.add"].parent == ctx.sections[1]
    and registered["menu2." .. PAGE .. ".cooldownManager.editor.actions"].parent == ctx.sections[1],
    "Basics must hold Blizzard's settings, the pulse mover, Add bar, Bar actions and the DoT picker/preset")
-- Edit Mode is the host toolbar's button (UX12 D2): the card has no move action.
assert(registered["menu2." .. PAGE .. ".cooldownManager.action.move"] == nil
    and registered["menu2." .. PAGE .. ".cooldownManager.action.blizzard"], "the card still offers its own Edit Mode button")
assert(ctx.sections[1].title == "Cooldown Manager" and ctx.sections[1].defaultOpen,
    "the module header must identify its scope and start open")
for _, section in ipairs(ctx.sections) do
    for _, child in ipairs(section.children or {}) do
        if child.kind == "Button" and section ~= ctx.sections[1] then
            assert(child._msuf2SkipHistoryCheckpoint, "page button takes a history snapshot: " .. tostring(child.text))
        end
    end
end
assert(not ctx.headers, "suite pages have no page header")
assert(runtimeLoads == 0 and not S.CooldownManagerBarEntries, "the runtime must load on activation, not while building")
for _, section in ipairs(ctx.sections) do assert(section.finished, "section not finished: " .. section.sectionId) end
M.activeKey, ctx.moduleView = PAGE, spec.variantKey(PAGE)
ctx.fixedPreview.record.onActivate()
assert(runtimeLoads == 1 and runtime.previewOn == true, "activation did not load the runtime and start its preview mode")
assert(ctx.fixedPreview.section.expander.expanded, "preferred expanded preview did not open")
M.RequestRefresh()
assert(runtime.rendered and runtime.rendered.slot == "ess", "preview did not render the selected bar")
assert(runtime.frame.points[1][1] == "CENTER", "preview frame is not centered on the stage")
local ui = Page.ui
-- A click on a painted number edits the bar that owns it. A click on the
-- remaining icon, right-click and dragging retain the spell editor routes.
do
    local oldBridge, oldX, oldY, oldMenu = M.SearchBridge, cursorX, cursorY, P.AnchoredContextMenu
    local button = Page.NewPreviewHit(ui, 1)
    local icon = Widget("Frame", ui.canvas)
    button.key, button.region = "test", icon
    local function Label()
        local label = Widget("FontString", icon)
        label.left, label.bottom, label.right, label.top = 100, 100, 140, 140
        label.GetStringWidth = function() return 12 end
        label:SetText("3")
        return label
    end
    local landed
    M.SearchBridge = { OpenSearchTarget = function(page, _, _, _, _, exact)
        assert(page == "suite_cooldownManager" and exact.sectionId == "suite_cooldownManager_text")
        landed = exact.settingKey
        return true, true, true
    end }
    local function Check(field)
        landed = nil
        button.scripts.OnClick(button, "LeftButton")
        assert(landed == "msufsuite.cooldownManager.c1_" .. field, "missed " .. field .. ": " .. tostring(landed))
    end
    cursorX, cursorY = 120, 120
    icon.count = Label()
    Check("stackSize")
    cursorY = 105
    assert(not P.PreviewInteraction.UnderGlyph(icon.count), "unused height stole an icon click")
    cursorY = 120
    icon.count:Hide()
    icon.keyText = Label()
    Check("keybindSize")
    local countdown = Label()
    icon.cd = Widget("Cooldown", icon)
    icon.cd.GetCountdownFontString = function() return countdown end
    local choices = {}
    P.AnchoredContextMenu = function(owner, build) choices = Support.ReadOverlapMenu(owner, build) end
    landed = nil
    button.scripts.OnClick(button, "LeftButton")
    assert(#choices == 2 and not landed, "overlapping glyphs must offer both settings")
    choices[1].enter()
    choices[1].leave()
    assert(not landed, "hovering an overlapping glyph opened its settings")
    button.key = "reused"
    choices[1].choose()
    assert(not landed, "a recycled preview icon accepted a stale choice")
    icon.keyText:Hide()
    Check("cdSize")
    button:Hide()
    icon:Hide()
    M.SearchBridge, cursorX, cursorY, P.AnchoredContextMenu = oldBridge, oldX, oldY, oldMenu
end
do
    function runtime.Surface(slot)
        local anchor = runtime.hud[slot].anchor
        for _, canvas in ipairs(anchor.children) do
            for _, child in ipairs(canvas.children or {}) do
                if child.ui and child.ui.slot == slot then return child.ui end
            end
        end
    end
    local essential, buff = assert(runtime.Surface("ess")), assert(runtime.Surface("buf"))
    do
        local first, other = essential.hits[1], buff.hits[1]
        local x, y, menu, selectBar = cursorX, cursorY, P.AnchoredContextMenu, Page.Select
        local choices, selected, saved = {}, nil, {}
        for _, hit in ipairs({ first, other }) do
            saved[hit] = { hit.GetRect, hit.GetEffectiveScale, hit.IsMouseEnabled }
            hit.GetRect = function() return 1500, 70, 30, 30 end
            hit.GetEffectiveScale = function() return 1 end
            hit.IsMouseEnabled = function() return true end
        end
        cursorX, cursorY = 1510, 80
        P.AnchoredContextMenu = function(owner, build) choices = Support.ReadOverlapMenu(owner, build) end
        Page.Select = function(slot) selected = slot return false end
        first.scripts.OnClick(first, "LeftButton")
        assert(#choices == 2 and choices[1].label ~= choices[2].label and not selected, "overlap across cooldown bars")
        choices[2].choose()
        assert(selected == "buf", "the covered cooldown icon must select its own bar")
        for hit, methods in pairs(saved) do hit.GetRect, hit.GetEffectiveScale, hit.IsMouseEnabled = unpack(methods, 1, 3) end
        cursorX, cursorY, P.AnchoredContextMenu, Page.Select = x, y, menu, selectBar
    end
    assert(essential.hits[1]:IsVisible() and essential.hits[1].points[1][2] == runtime.hud.ess.icon
        and buff.hits[1].points[1][2] == runtime.hud.buf.icon and essential.plus:IsVisible(),
        "opening CDM must mount buttons on its actual, visible icons")
    assert(essential.hits[1].ui.drag.host.scripts.OnUpdate == nil and ui.screenEditor, "live editing armed idle work")
    assert(registered["menu2." .. PAGE .. ".cooldownManager.action.editOnScreen"] == nil, "live editing needs no opt-in")
end
assert(ui.chips.ess.shown and ui.chips.ess.active and ui.chips.c1.shown == false and ui.addChip.shown,
    "bar chips must show enabled bars, the selection and + Add bar")
assert(ui.addChip.role == "success"
    and registered["menu2." .. PAGE .. ".cooldownManager.editor.add"].role == "success",
    "both Add bar buttons must use the green success action")
assert(ui.chips.c1.chevron and ui.chips.c6.chevron and not ui.chips.ess.chevron,
    "custom bar actions need a visible dropdown arrow")
assert(registered["menu2." .. PAGE .. ".cooldownManager.preview.bar.ess"] == ui.chips.ess
    and registered["menu2." .. PAGE .. ".cooldownManager.preview.simulate"]
    and registered["menu2." .. PAGE .. ".cooldownManager.editor.add"], "preview and bar actions lack search metadata")

-- Sections and coverage through template keys; the bar's name and type sit
-- in Basics.
local suffixes = {}
for _, suffix in ipairs(Page.CARD_SUFFIXES) do suffixes[suffix] = "card" end
for _, section in ipairs(Page.SECTIONS) do
    for _, suffix in ipairs(section.suffixes) do
        assert(not suffixes[suffix], "suffix listed twice: " .. suffix)
        suffixes[suffix] = section.id
    end
end
-- A hidden rule (the icon skin, chosen on MSUF's Icon Skins page) has no
-- control and so no section.
local cdmRules = Suite.SuiteCatalog.cooldownManager.rules
for suffix, key in pairs(CDM.KEYS.c1) do assert(suffixes[suffix] or cdmRules[key].hidden, "no section for " .. suffix) end
assert(suffixes.stackText == "text" and suffixes.textTop == "text" and suffixes.cdText == "text",
    "the text switches and Text on top belong to Text")
-- Every rule has exactly one control on the page (Basics takes its rules
-- from the topic sections, it does not repeat them).
local covered = {}
for _, widget in ipairs(ctx.widgets) do
    assert(widget.rowKind ~= "color", "Cooldown Manager still renders an inline color box")
    local key = widget.meta and widget.meta.settingKey
    if key then
        assert(not covered[key], "setting shown twice on the page: " .. key)
        covered[key] = widget
        local prefix = key:match("^msufsuite%.cooldownManager%.(%w+)_")
        assert(not prefix or prefix == "c1", "control bound to a live per-bar key: " .. key)
    end
end
for _, section in ipairs(ctx.sections) do
    if type(section.colorShortcut) == "table" then
        local targets = section.colorShortcut.options.getTargets()
        assert(#targets <= section.colorShortcut.options.maxTargets,
            "Cooldown Manager color shortcut truncates its targets")
        for _, target in ipairs(targets) do
            local key = target.sourceSettingKey or target.settingKey
            assert(not covered[key], "color shown twice on the page: " .. key)
            covered[key] = target
        end
    end
end
local catalog = Suite.SuiteCatalog[ID]
-- A bar's and the assisted icon's X and Y are set in Edit Mode: one line in their section
-- keeps their search entries (section, line, search help).
do
    local BAR_NOTE = { PAGE .. "_layout", "X and Y are set in Edit Mode: drag the bar or type them in its popup.",
        "Set in Edit Mode: drag the bar or type X and Y in its popup." }
    local ICON_NOTE = { PAGE .. "_cooldownManager_module",
        "Assisted icon X and Y are set in Edit Mode: drag the icon or type them in its popup.",
        "Set in Edit Mode: drag the icon or type X and Y in its popup." }
    local NOTES = { [CDM.KEYS.c1.x] = BAR_NOTE, [CDM.KEYS.c1.y] = BAR_NOTE, assistIconX = ICON_NOTE, assistIconY = ICON_NOTE }
    local PULSE_LINK = { ICON_NOTE[1], "Move in Edit Mode", ICON_NOTE[3] }
    NOTES.pulseX, NOTES.pulseY = PULSE_LINK, PULSE_LINK
    local checked = 0
    for key, rule in pairs(catalog.rules) do
        if not rule.hidden and not rule.previewOnly then
            local template = rule.suffix and CDM.KEYS.c1[rule.suffix] or key
            local note = NOTES[template] and registered["menu2." .. PAGE .. ".cooldownManager." .. template]
            assert(covered["msufsuite.cooldownManager." .. template] or note, "no menu control for " .. key)
            checked = checked + 1
        end
    end
    assert(checked > 500, "coverage check is vacuous")
    for key, spec in pairs(NOTES) do
        local note = registered["menu2." .. PAGE .. ".cooldownManager." .. key]
        assert(not covered["msufsuite.cooldownManager." .. key] and note and note.meta == nil
            and note.parent and note.parent.sectionId == spec[1], "the page still shows a row for " .. key)
        assert(note.points[1][2].text == spec[2], key .. "'s search hit does not land on the Edit Mode line")
        assert(cdmRules[key].help == spec[3], key .. "'s search hit does not say where the position is set")
    end
end
local function Control(suffix) return assert(covered["msufsuite.cooldownManager." .. (CDM.KEYS.c1[suffix] or suffix)], suffix) end
-- The former General section lives in Basics, each rule once: the two
-- lists side by side, then the switches; the bar's name and type follow.
assert(not registered["menu2." .. PAGE .. ".section.suite_cooldownManager_general.expanded"], "General is no section any more")
for _, section in ipairs(ctx.sections) do
    assert(section.sectionId ~= "suite_cooldownManager_general", "General must live in Basics")
end
local generalOrder = {}
for i, key in ipairs({ "blizzard", "soundChannel", "showGCD", "muteSounds", "readyGlowCombat" }) do
    local control = Control(key)
    assert(control.parent == ctx.sections[1] and control.meta.sectionId == PAGE .. "_cooldownManager_module",
        "Basics lacks " .. key)
    for index, widget in ipairs(ctx.widgets) do if widget == control then generalOrder[i] = index end end
end
for i = 2, #generalOrder do assert(generalOrder[i] > generalOrder[i - 1], "Basics rules out of order") end
for _, suffix in ipairs(Page.CARD_SUFFIXES) do
    assert(Control(suffix).parent == ctx.sections[1], "Basics lacks the bar's " .. suffix)
end
local kindList = Control("kind").row.values
assert(kindList[1].text == "Cooldown bar" and kindList[2].text == "Buff icon bar" and kindList[3].text == "Timer bar",
    "one name per bar type")
-- Blizzard's choices explain themselves; the current one says what runs now.
local blizzardList = Control("blizzard").row.values
local offTip = blizzardList[1].tooltip(blizzardList[1])
assert(offTip:find("stops completely", 1, true) and offTip:find("Right now: Blizzard's bars are off.", 1, true)
    and not blizzardList[2].tooltip(blizzardList[2]):find("Right now", 1, true), "Blizzard's choices lack their reasons")
-- The sound channel means nothing while the module's sounds are muted.
M.RequestRefresh()
assert(Control("soundChannel").enabled, "the sound channel must be editable")
Config().muteSounds = true
M.RequestRefresh()
assert(not Control("soundChannel").enabled and Control("muteSounds").enabled, "muted sounds must grey the channel")
Config().muteSounds = false
M.RequestRefresh()

------------------------------------------------------------------ selected bar mapping
local picker
for _, widget in ipairs(ctx.widgets) do
    if widget.meta and tostring(widget.meta.controlId):find("editor%.selected") then picker = widget end
end
assert(picker and picker.meta.historyMode == "none", "bar selector must be ephemeral")
-- Six built-in bars (Defensives and Potions and racials among them), then the
-- six custom bars: c1 is the seventh entry.
assert(#CDM.SLOTS == 12 and #picker.values() == #CDM.SLOTS, "bar selector lists every slot")
assert(picker.values()[3].value == "def" and picker.values()[4].value == "ext" and picker.values()[7].value == "c1"
    and picker.values()[7].text:find("(off)", 1, true) and not picker.values()[6].text:find("(off)", 1, true),
    "bar selector order: built-in bars first, custom bars after, off custom bars marked")
-- The module and selected bar have distinct headers. Both can start the
-- selected bar, but disabling it leaves the module and every other bar on its saved setting.
do
    local toggle, bar = ctx.sections[1].headerSwitch, ctx.sections[2].headerSwitch
    assert(bar == Control("on") and bar.displayLabel == "Show this bar", "the bar switch must read Show this bar in its header")
    local enabled, selected, saved = Config().enabled, Page.selected, {}
    for _, slot in ipairs(CDM.SLOTS) do saved[slot.key] = Config()[CDM.KEYS[slot.key].on] end
    for _, slot in ipairs(CDM.SLOTS) do
        picker.set(slot.key)
        local other = {}
        for index, entry in ipairs(CDM.SLOTS) do
            local key = CDM.KEYS[entry.key].on
            Config()[key] = index % 2 == 0
            if entry.key ~= slot.key then other[key] = Config()[key] end
        end
        local key = CDM.KEYS[slot.key].on
        Config().enabled, Config()[key] = false, false
        M.RequestRefresh()
        assert(bar.enabled and not bar.get(), "the bar switch must be usable with the module off")
        local writes = historyWrites
        bar.set(true)
        assert(toggle.get() and bar.get() and Config()[key], "Enable must start the selected bar: " .. slot.key)
        assert(historyWrites == writes + 1, "starting a bar and the module must share one history change")
        bar.set(false)
        assert(toggle.get() and not bar.get() and not Config()[key], "turning off the bar must leave the module on")
        toggle.set(false)
        assert(ctx.moduleView == "off", "disabling the module did not select the off card")
        toggle.set(true)
        assert(ctx.moduleView == "on", "enabling the module did not restore the editor")
        assert(toggle.get() and bar.get(), "the module switch must still start the selected bar")
        toggle.set(false)
        assert(not toggle.get() and not bar.get() and Config()[key], "module off must retain the bar preference")
        combat = true
        M.RequestRefresh()
        assert(not bar.enabled, "the bar switch must be disabled in combat")
        bar.set(true)
        toggle.set(true)
        combat = false
        assert(not toggle.get() and not bar.get() and Config()[key], "combat must refuse both enable writes")
        assert(ctx.moduleView == "off", "combat changed the selected module view")
        assert(Page.OpenBarMenu(picker, slot.key), "could not open the bar actions: " .. slot.key)
        assert(lastDropdown.values[1].value == "show", "the bar actions must offer Show when the module is off")
        lastDropdown.onSelect("show")
        assert(ctx.moduleView == "on", "showing a bar did not restore the editor")
        assert(toggle.get() and bar.get(), "Show this bar must work from the bar actions: " .. slot.key)
        for otherKey, value in pairs(other) do
            assert(Config()[otherKey] == value, "the selected bar switch changed another bar: " .. otherKey)
        end
    end
    Config().enabled = enabled
    for _, slot in ipairs(CDM.SLOTS) do Config()[CDM.KEYS[slot.key].on] = saved[slot.key] end
    picker.set(selected)
end
local size = Control("size")
local c1Size = Config().c1_size
picker.set("uti")
assert(Page.selected == "uti" and size.get() == Config().uti_size, "size control did not follow the selected bar")
size.set(50)
assert(Config().uti_size == 50 and Config().c1_size == c1Size and Config().ess_size ~= 50, "keyFn write hit the wrong bar")
local order, openSections = {}, {}
for i, section in ipairs(ctx.sections) do
    order[i] = section.sectionId:gsub("^suite_cooldownManager_", "")
    if section.defaultOpen then openSections[#openSections + 1] = order[i] end
end
assert(table.concat(order, ",") == "cooldownManager_module,basics,spells,layout,look,text,effects,buffs,barstyle,visibility",
    "unexpected section order: " .. table.concat(order, ","))
assert(table.concat(openSections, ",") == "cooldownManager_module,basics", "only the module and bar Basics start open: "
    .. table.concat(openSections, ","))
assert(ctx.sections[3].title == "All spells", "the full list needs a distinct caption")
assert(registered["menu2." .. PAGE .. ".cooldownManager.spells.add"] == ui.grid.plus,
    "the grid plus must be the only Add spells target in its section")
assert(ui.sections.barstyle.title == "Timer bar style", "the timer bar section says what it styles")
assert(ctx.sections[2]._msuf2CollapsibleEntry.label.text == "Basics: Utility cooldowns"
    and ui.sections.layout._msuf2CollapsibleEntry.label.text:find("Utility cooldowns", 1, true),
    "section headers do not name the selected bar")
-- Basics holds the most used settings of the bar, the attachment complete.
for _, suffix in ipairs({ "on", "size", "perRow", "laterPerRow", "laterSize", "maxIcons", "anchor", "side", "gap", "align" }) do
    assert(Control(suffix).parent == ctx.sections[2], "Basics lacks " .. suffix)
end
assert(Control("grow").parent == ui.sections.layout and Control("zoom").parent == ui.sections.look,
    "Layout and Look keep the rest")
-- The docked editor keeps the same bar and icon visibility settings together.
for _, suffix in ipairs({ "vis", "alpha", "oocAlpha", "hideReady", "cooldownFixed", "hiddenAlpha", "fadeTime" }) do
    assert(Control(suffix).parent == ui.sections.visibility, "Visibility lacks " .. suffix)
end
assert(Control("itemQuality").parent == ui.sections.look and Control("itemCountRest").parent == ui.sections.look)
assert(Control("readyAlpha").parent == ui.sections.effects and Control("cdAlpha").parent == ui.sections.effects)
for _, suffix in ipairs({ "cdText", "stackText", "textTop", "stackPos" }) do
    assert(Control(suffix).parent == ui.sections.text, "Text lacks " .. suffix)
end
local textTop = Control("textTop").row.values
assert(#textTop == 2 and textTop[1].text == "Stacks" and textTop[2].text == "Countdown", "Text on top choices")
picker.set("buf")
M.RequestRefresh()
assert(Control("centerFirst").enabled, "Buffs centered-first switch must be clickable after selection")
Control("centerFirst").set(true)
assert(Config()[CDM.KEYS.buf.centerFirst] == true and Control("centerFirst").get() == true,
    "Buffs centered-first switch must write and read the selected bar setting")
Control("centerFirst").set(false)
picker.set("bar")
M.RequestRefresh()
assert(not size.enabled and Control("barWidth").enabled and not Control("desat").enabled and Control("pandemic").enabled,
    "controls must follow the bar type of the selected bar")
assert(Control("grow").enabled and not Control("spacing").enabled and Control("zoom").enabled,
    "the built-in Buff bars row has fixed spacing but can override icon zoom")
assert(not Control("name").enabled and not Control("kind").enabled, "built-in bars cannot be renamed or retyped")
assert(not Control("glowStyle").enabled and not Control("glowTint").enabled,
    "the built-in Buff bars row has no bar-level glow look")
picker.set("c2")
M.RequestRefresh()
assert(not size.enabled and Control("on").enabled, "a disabled custom bar must still be switchable")
Config().c2_on = true
M.RequestRefresh()
assert(Control("name").enabled and Control("kind").enabled and size.enabled and Control("desat").enabled
    and not Control("barWidth").enabled, "custom cooldown bar gates are wrong")
Config().c2_kind, Config().c2_showIconBorder = 3, true
M.RequestRefresh()
assert(not size.enabled and Control("barWidth").enabled, "custom bar type change did not re-gate controls")
-- A custom Buff bar bar keeps what the runtime reads for it.
for suffix in pairs(Page.KIND3_EXTRA) do
    local control = Control(suffix)
    assert(control.sourceSettingKey and control.isEnabled() or control.enabled,
        "custom buff bars use " .. suffix)
end
assert(Control("grow").enabled and not Control("perRow").enabled and not Control("vertical").enabled
    and not Control("desat").enabled, "custom buff bar gates are wrong")
-- Custom buff bars of both types keep the glow look their aura glows use.
for _, kind in ipairs({ 3, 2 }) do
    Config().c2_kind = kind
    M.RequestRefresh()
    for suffix in pairs(Page.AURA_EXTRA) do
        assert(Page.Relevant("c2", suffix), "custom buff bars (type " .. kind .. ") use " .. suffix)
    end
    assert(Control("glowStyle").enabled and Control("glowTint").enabled and not Control("readyGlow").enabled,
        "custom buff bar glow look gates are wrong (type " .. kind .. ")")
end
Config().c2_kind, Config().c2_showIconBorder = 1, false
-- The bar name commits to the bar it was typed for, even when the bar
-- changes before the input loses focus.
local nameInput = Control("name")
M.RequestRefresh()
Fire(nameInput, "OnEditFocusGained")
nameInput.focus = true
nameInput.scripts.OnEditFocusLost = function(self) self.set("Typed name") end
nameInput.ClearFocus = function(self) self.focus = false; Fire(self, "OnEditFocusLost") end
picker.set("c3")
assert(Config().c2_name == "Typed name" and Config().c3_name == "" and not nameInput.focus,
    "the pending name was not committed to its own bar before the switch")
assert(nameInput.get() == "" and nameInput._cdmSlot == nil, "the name input did not follow the new bar")
nameInput.scripts.OnEditFocusLost, nameInput.ClearFocus = nil, nil
Fire(nameInput, "OnEditFocusGained")
Page.selected = "c4"
nameInput.set("Late")
assert(Config().c3_name == "Late" and Config().c4_name == "", "a late commit wrote the name to another bar")
Fire(nameInput, "OnEditFocusLost")
nameInput.set("Now")
assert(Config().c4_name == "Now", "an unfocused write must follow the selected bar")
Config().c2_name, Config().c3_name, Config().c4_name = "", "", ""
Config().c2_on = false
picker.set("c2")
picker.set("ess")
M.RequestRefresh()
local anchor = Control("anchor")
assert(anchor.row.values[2].disabled and anchor.row.values[2].text == "Essential cooldowns"
    and anchor.row.values[2].tooltip(anchor.row.values[2]) == "A bar cannot attach to itself.", "a bar cannot attach to itself")
-- Utility follows Essential, Buffs follows Utility, Buff bars follows Buffs:
-- attaching Essential to any of them would close a loop (the runtime then
-- frees every bar of it). Defensives sit on the player frame.
for i, slot in ipairs({ "uti", "buf", "bar" }) do
    local item = anchor.row.values[CDM.SLOT_INDEX[slot] + 1]
    assert(item.disabled and item.loopOf == slot, "attach loop offered: " .. slot)
    local tip = item.tooltip(item)
    assert(tip:find(Page.BarName(slot), 1, true) and tip:find("loop", 1, true), "the loop entry must say why: " .. tip)
end
assert(not anchor.row.values[CDM.SLOT_INDEX.def + 1].disabled and not anchor.row.values[CDM.SLOT_INDEX.c1 + 1].disabled
    and anchor.row.values[CDM.SLOT_INDEX.def + 1].tooltip(anchor.row.values[CDM.SLOT_INDEX.def + 1]) == nil,
    "bars outside the chain stay selectable")
-- Old settings that already hold a loop say so in the summary.
Config().ess_anchor = CDM.SLOT_INDEX.uti + 1
assert(Page.InLoop("ess") and Page.InLoop("uti") and not Page.InLoop("buf")
    and Page.Summary("ess"):find("loop", 1, true), "a loop in saved settings is not reported: " .. Page.Summary("ess"))
Config().ess_anchor = 1
M.RequestRefresh()
assert(not Page.InLoop("ess") and not anchor.row.values[CDM.SLOT_INDEX.def + 1].disabled, "the loop check stuck")
-- Send excess cooldowns to: only another cooldown bar takes them (the
-- runtime routes nothing else); each refused target says why.
do
    local overflow = Control("overflow").row.values
    local own, buffs, utility = overflow[CDM.SLOT_INDEX.ess + 1], overflow[CDM.SLOT_INDEX.buf + 1], overflow[CDM.SLOT_INDEX.uti + 1]
    assert(overflow[1].value == 1 and not overflow[1].disabled and overflow[1].tooltip == nil, "Off stays selectable")
    assert(own.disabled and own.tooltip(own) == "A bar cannot send cooldowns to itself.", "a bar takes its own excess")
    assert(buffs.disabled and buffs.text == Page.BarName("buf") and buffs.tooltip(buffs) == "Only a cooldown bar can take excess cooldowns.",
        "an aura bar is offered as a destination for excess cooldowns")
    -- With a limit set, a valid destination has no inactive reason; unlimited gives one.
    assert(utility.tooltip(utility) == "Overflow needs a Maximum icons limit above 0.")
    Config().ess_maxIcons = 3
    assert(not utility.disabled and utility.tooltip(utility) == nil and Page.OverflowReason("ess") == nil
        and utility.text == Page.BarName("uti"), "another cooldown bar stays selectable")
    Config().ess_maxIcons = 0
end
-- Attach targets: Free, the twelve bars, then MSUF's player and target frames
-- and any other frame by name (appended last).
local anchors = anchor.row.values
assert(#anchors == #CDM.SLOTS + 4 and #anchors == #CDM.ANCHOR_LABELS, "attach list must end with the two unit frames and Other frame")
assert(CDM.FRAME_ANCHORS[14] == "player" and CDM.FRAME_ANCHORS[15] == "target" and not CDM.FRAME_ANCHORS[13]
    and not CDM.FRAME_ANCHORS[16] and CDM.OTHER_ANCHOR == 16, "frame targets must follow the last bar")
local function FrameTargetsIntact()
    for i, label in pairs({ [14] = "Player frame", [15] = "Target frame", [16] = "Other frame" }) do
        local item = anchors[i]
        if item.value ~= i or item.text ~= label or item.translate == false or item.disabled then return false end
    end
    return true
end
assert(FrameTargetsIntact(), "frame targets must keep their own translated labels and stay selectable")
-- Renaming a bar repaints only the bar entries.
Config().c6_name = "Cast bars"
picker.set("c6")
M.RequestRefresh()
assert(anchors[13].text == "Cast bars" and anchors[13].translate == false and anchors[13].disabled,
    "bar entries carry the bars' own names")
assert(FrameTargetsIntact() and not anchors[12].disabled, "repainting the bar entries renamed or disabled a frame target")
Config().c6_name = ""
picker.set("ess")
M.RequestRefresh()
assert(anchors[13].text == "Custom bar 6" and FrameTargetsIntact(), "frame targets drifted after the repaint")
-- A bar on a unit frame is attached, not placed freely.
assert(Config().def_anchor == 14 and Config().ext_anchor == 14, "Defensives and Potions and racials sit on the player frame")
local defSummary = Page.Summary("def")
assert(defSummary:find("Player frame", 1, true) and not defSummary:find("placed freely", 1, true),
    "bar summary must name the unit frame a bar is attached to: " .. defSummary)
assert(Page.Summary("uti"):find("Essential cooldowns", 1, true) and Page.Summary("ess"):find("placed freely", 1, true),
    "bar summary for bar attaches and free bars")
-- A bar on any other frame names it, or "Other frame" until it has a name.
local utiAnchor = Config().uti_anchor
Config().uti_anchor, Config().uti_anchorFrame = CDM.OTHER_ANCHOR, "ChatFrame1"
assert(Page.Summary("uti"):find("ChatFrame1", 1, true) and not Page.Summary("uti"):find("placed freely", 1, true),
    "bar summary must name the frame a bar is attached to: " .. Page.Summary("uti"))
Config().uti_anchorFrame = ""
assert(Page.Summary("uti"):find("Other frame", 1, true), "bar summary without a frame name: " .. Page.Summary("uti"))
Config().uti_anchor = utiAnchor
Control("grow").set(2)
assert(runtime.grow == "ess" and Config().ess_grow == 2 and Config().ess_y == -123, "grow change did not keep the bar in place")
Control("vertical").set(true)
M.RequestRefresh()
assert(runtime.vertical == "ess" and Config().ess_vertical and Config().ess_x == 17, "orientation change did not keep the bar in place")
assert(Control("grow").row.values[2].text == "Left", "vertical bars grow left or right")
-- "Reset section" resets the selected bar's own keys only. The built-in Buff
-- bars row has no icon look and Essential cooldowns only the pandemic window
-- of the buff rules: their resets must leave custom bar 1's template keys
-- alone. The pandemic window's look sits right under its switch in Buffs.
do
    local listed
    for _, spec in ipairs(Page.SECTIONS) do if spec.id == "buffs" then listed = table.concat(spec.suffixes, ",") end end
    assert(listed and listed:find("pandemic,pandemicStyle,pandemicColor,pandemicSize", 1, true),
        "the pandemic window's style, color and thickness follow its switch in Buffs: " .. tostring(listed))
    local look, buffs = ui.sections.look, ui.sections.buffs
    assert(look.title == "Look" and buffs.title == "Buffs", "unexpected section order for the reset check")
    assert(catalog.rules.ess_showIconBorder.label == "Show icon border")
    Control("showIconBorder").set(true)
    assert(Config().ess_showIconBorder == true and Config().c1_showIconBorder == false,
        "the icon-border switch must affect only the selected bar")
    assert(look._msufSuiteSectionReset() and Config().ess_showIconBorder == false,
        "the selected bar's Look reset must turn its border off")
    Config().c1_zoom, Config().c1_border, Config().c1_pandemic = 20, 3, false
    Config().bar_strata, Config().ess_pandemic, Config().ess_pandemicStyle, Config().ess_pandemicSize = 1, false, 1, 6
    picker.set("bar")
    assert(look._msufSuiteSectionReset(), "the Look reset of the Buff bars row wrote nothing")
    assert(Config().c1_zoom == 20 and Config().c1_border == 3, "a Buff bars section reset reset custom bar 1")
    assert(Config().bar_strata == catalog.rules.bar_strata.default, "the Buff bars row's own Look setting was not reset")
    picker.set("ess")
    assert(buffs._msufSuiteSectionReset() and Config().ess_pandemic == catalog.rules.ess_pandemic.default
        and Config().ess_pandemicStyle == catalog.rules.ess_pandemicStyle.default
        and Config().ess_pandemicSize == catalog.rules.ess_pandemicSize.default,
        "Essential cooldowns reset their own pandemic window switch and look, their buff rules")
    assert(Config().c1_pandemic == false, "an Essential cooldowns section reset reset custom bar 1")
    picker.set("c1")
    assert(look._msufSuiteSectionReset() and Config().c1_zoom == catalog.rules.c1_zoom.default
        and Config().c1_border == catalog.rules.c1_border.default, "custom bar 1's own Look reset failed")
    Config().c1_pandemic = true
    picker.set("ess")
end

------------------------------------------------------------------ list edits
local grid = ui.grid
assert(grid.count == 3 and Keys("ess") == "b1,b2,b3", "tile grid does not show the resolved bar")
-- A settings write that cannot change the tiles asks the runtime for nothing
-- (a slider drag repaints every tick); the tiles' inputs still do.
local entryCalls, barEntries = 0, S.CooldownManagerBarEntries
S.CooldownManagerBarEntries = function(slot) entryCalls = entryCalls + 1; return barEntries(slot) end
M.RequestRefresh()
local calls = entryCalls
assert(calls == 1, "the tile grid did not notice the runtime changed")
Control("zoom").set(12)
Control("swipeAlpha").set(40)
Control("size").set(41)
M.RequestRefresh()
assert(entryCalls == calls, "a look or layout slider tick rebuilt the spell tiles")
Control("maxIcons").set(2)
assert(entryCalls == calls + 1, "the icon cap changes which tiles are marked")
Control("maxIcons").set(0)
Config().c4_kind = 2
M.RequestRefresh()
assert(entryCalls == calls + 3, "a bar type change moves entries between bars")
Config().c4_kind = 1
M.RequestRefresh()
S.CooldownManagerBarEntries = barEntries
M.RequestRefresh()
-- The menu, entry pass and release of simulated icons can all happen on different refreshes.
do (function()
    local reads, checks = 0, 0
    local keys, entries, choices = {}, {}, { b2 = { hideReady = true } }
    for i, row in ipairs(barEntries("ess")) do
        keys[i], entries[row.key] = row.key, row
        row.slot, row.hidden, row.ov = "ess", false, choices[row.key]
    end
    local view, behavior, preview = { kind = CDM.KIND.COOLDOWN }, {}, {}
    local function None() end
    local exports = {}
    local cdm = {
        M = { active = true }, Const = CDM, EMPTY = {}, views = { ess = view }, Flush = { behavior = behavior }, Preview = preview,
        Cold = None, Choices = function() return choices end, DisplayRules = { PotionTexture = None },
        Resolve = { Keys = function() reads = reads + 1 return keys end, Hosts = None, OverflowTarget = None },
        entries = setmetatable({}, { __index = function(_, key) checks = checks + 1 return entries[key] end }),
    }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Exports.lua"))("runtime", {
        NS = { CDM = CDM, IsSecret = IsSecret }, Suite = exports, CDM = cdm,
    })
    S.CooldownManagerEmptyRules, S.CooldownManagerBarEntries = exports.CooldownManagerEmptyRules, exports.CooldownManagerBarEntries
    grid:Refresh()
    local tile, live = grid:Tile("b1"), entries.b1
    local neighbor, originals = grid:Tile("b2"), {}
    local anchors, untouched, marks = 0, 0, 0
    local paint = assert(grid.ui.PaintHitMarks)
    grid.ui.PaintHitMarks = function(...) marks = marks + 1 return paint(...) end
    for _, method in ipairs({ "ClearAllPoints", "SetPoint", "SetTexture", "SetAlpha", "SetDesaturated", "SetShown", "SetColorTexture", "Show" }) do
        local name, original = method, assert(methods[method])
        originals[name] = original
        methods[name] = function(self, ...)
            if self == neighbor or self.parent == neighbor then untouched = untouched + 1 end
            if self.grid == grid and (name == "SetPoint" or name == "ClearAllPoints") then anchors = anchors + 1 end
            return original(self, ...)
        end
    end
    for _, simulated in ipairs({ false, true }) do
        for field, mark in pairs({ hideOutOfStock = "empty", hideNoCharges = "charges" }) do
            live.charges = mark == "charges"
            for _, on in ipairs({ true, false }) do
                local before, previous, painted = reads, tile.hiddenBy, marks
                preview.sim, view[field], behavior.ess = simulated, on, true
                grid:Refresh()
                behavior.ess = nil
                if simulated then
                    runtime.editor(true)
                    grid:Refresh()
                    preview.sim = false
                end
                assert(reads == before and tile.hiddenBy == previous, "the menu consumed a pending rule change")
                live.empty = on
                runtime.editor(true)
                local step = simulated and "released " or "settled "
                assert(tile.hiddenBy == (on and mark or nil) and tile.ruleMark.shown == on, step .. mark .. " rule left the visible eye stale")
                assert(neighbor.shown and neighbor.hiddenBy == "ready" and neighbor.ruleMark.shown, "the visible control changed")
                assert(anchors == 0 and untouched == 0, ("isolated rule rewrote %d outer anchors and %d neighbor widgets"):format(anchors, untouched))
                assert(reads == before and marks == painted + 1, "a rule change rebuilt the list or missed the preview")
                local settled = checks
                grid:Refresh()
                runtime.editor(true)
                assert(reads == before and checks == settled and marks == painted + 1, "an unchanged rule rechecked spell rows")
            end
        end
    end
    for name, original in pairs(originals) do methods[name] = original end
    grid.ui.PaintHitMarks = paint
    -- A settled editor callback already checked the player. A later menu
    -- refresh must still check its own target, even on the same frame.
    do
        local get, blocked, target = S.CooldownManagerSpec, Page.EditorBlocked, Page.targetSpec
        local players, checks = 0, 0
        S.CooldownManagerSpec = function(...) players = players + 1 return get(...) end
        Page.EditorBlocked = function(...) checks = checks + 1 return blocked(...) end
        for _, selected in ipairs({ false, true }) do
            Page.targetSpec = selected and runtime.specID or nil
            for _, on in ipairs({ true, false }) do
                local previous, rows = players, reads
                live.charges, live.empty, view.hideOutOfStock = false, on, on
                runtime.editor(true)
                assert(tile.hiddenBy == (on and "empty" or nil) and tile.ruleMark.shown == on and reads == rows)
                assert(players == previous + 1, ("changed %s editor queried the player spec %d times"):format(
                    selected and "selected" or "automatic", players - previous))
                local settled = checks
                grid:Refresh()
                assert(checks == settled + 1 and reads == rows, "a later menu refresh reused the editor's target")
            end
        end
        S.CooldownManagerSpec, Page.EditorBlocked, Page.targetSpec = get, blocked, target
    end
    for field, mark in pairs({ hideOutOfStock = "empty", hideNoCharges = "charges" }) do
        live.charges, live.empty, view[field] = mark == "charges", true, true
        grid:Refresh()
        assert(tile.hiddenBy == mark and tile.ruleMark.shown)
        local before, checked = reads, checks
        preview.sim, behavior.ess = true, true
        grid:Refresh()
        behavior.ess, preview.sim = nil, false
        runtime.editor(true)
        assert(checks == checked and reads == before, "unrelated behavior rechecked unchanged reasons")
        for _, restored in ipairs({ false, true }) do
            preview.sim = true
            for _, on in ipairs({ false, true }) do
                view[field], behavior.ess = on, true
                grid:Refresh()
                behavior.ess = nil
                runtime.editor(true)
            end
            assert(checks == checked and reads == before and tile.hiddenBy == mark, "read held icons during two rule changes")
            preview.sim, live.empty = false, not restored
            grid:Refresh()
            runtime.editor(true)
            assert(tile.hiddenBy == (not restored and mark or nil) and tile.ruleMark.shown == not restored,
                "stale " .. mark .. " after two changes in one simulation")
            assert(reads == before and grid:Tile("b2").hiddenBy == "ready", "wrong repaint after release")
            checked = checks
            grid:Refresh()
            runtime.editor(true)
            assert(checks == checked, "release was consumed twice")
        end
        view[field] = false
        grid:Refresh()
    end
    view.hideOutOfStock, live.charges, live.empty = true, false, true
    grid:Refresh()
    assert(tile.hiddenBy == "empty")
    local count = reads
    view = { kind = CDM.KIND.COOLDOWN, hideOutOfStock = true, hideNoCharges = false }
    cdm.views.ess, live.empty = view, false
    runtime.editor(true)
    assert(not tile.hiddenBy and reads == count, "a replacement view with the same rule kept its old reason")
    view.hideOutOfStock = false
    grid:Refresh()
    local before = reads
    view.hideOutOfStock = true
    grid:Refresh()
    assert(reads == before, "stocked items do not change the exported reason")
    view.hideOutOfStock, view.hideNoCharges, live.charges, live.empty = false, true, true, true
    grid:Refresh()
    assert(tile.hiddenBy == "charges" and reads == before, "reopening the list missed a settled rule without a screen callback")
    view.hideNoCharges, preview.sim, grid.valid = false, true, false
    grid:Refresh()
    assert(reads == before + 1 and tile.hiddenBy == "charges", "first paint during simulation lost the previous state")
    preview.sim, live.empty = false, false
    grid:Refresh()
    assert(not tile.hiddenBy and reads == before + 1, "return without an editor callback missed the first live result")
    -- List details use the workspace's actual short bar names. Keep its page
    -- hooks and registration separate from the compact editor under test.
    local previousName = Page.ShortName
    do
        local host = setmetatable({ EditorShell = {}, CDMPage = setmetatable({}, { __index = Page }) }, { __index = P })
        host.T = setmetatable({ spacing = { optical = 2, xs = 4, md = 12 },
            controlHeights = { button = 24, buttonMini = 18, inputCompact = 18 } }, { __index = T })
        -- Register the workspace and its rows without attaching a second editor.
        function host.EditorShell.Register(id, spec, adapter)
            local registry = host.EditorRegistry.Register(id, spec)
            local mod = host.EditorRegistry.Module(id)
            mod.adapter = adapter
            local rows = host.EditorSettingRows.New(mod)
            for name, build in pairs(adapter.Editors) do rows.EDITORS[name] = build end
            return registry, mod
        end
        for _, file in ipairs({ "Menu/EditorRegistry", "Menu/EditorSettingRows",
            "Pages/CooldownManager/CooldownManagerHomesData", "Pages/CooldownManager/CooldownManagerWorkspace" }) do
            local chunk = assert(loadfile(root .. "/MSUF_Suite_Options/" .. file .. ".lua"))
            setfenv(chunk, strict)("MSUF_Suite_Options", host)
        end
        assert(host.EditorRegistry.Module(Page.ID).rows.EDITORS.spells, "missing workspace list editor")
        Page.ShortName = assert(rawget(host.CDMPage, "ShortName"))
    end
    -- The single-column list adds a checked removal button to each row.
    local makeCheck, paintCheck = T.MenuCheck, T.PaintMenuCheck
    T.MenuCheck = function(parent)
        local box = Widget("Frame", parent)
        return box, box:CreateTexture(), box:CreateTexture()
    end
    T.PaintMenuCheck = function(box, fill, tick, checked)
        assert(fill.parent == box and tick.parent == box and checked)
        fill:SetShown(checked)
        tick:SetShown(checked)
    end
    -- PaintEdge uses the Menu2 list surfaces at creation and on hover.
    local baseColor, hoverColor = T.colors.pillBase, T.colors.pillHover
    T.colors.pillBase = { 0.055, 0.098, 0.161, 0.94 }
    T.colors.pillHover = { 0.063, 0.145, 0.255, 0.96 }
    local list = Page.CreateTileGrid(ctx, Widget("Frame"), 0, 0, 325, true)
    local updates = 0
    list.ui = { PaintHitMarks = function() updates = updates + 1 end }
    local last = entries.b3
    live.charges, last.charges = false, true
    list:Refresh()
    T.MenuCheck, T.PaintMenuCheck = makeCheck, paintCheck
    local first, third = list:Tile("b1"), list:Tile("b3")
    local label, other = first.detail:GetText(), third.detail:GetText()
    -- The grid can be built before its preview or before it has a page UI.
    local attached = list.ui
    for _, hasUI in ipairs({ false, true }) do
        list.ui = hasUI and {} or nil
        local rows, paints = reads, updates
        list.valid = false
        list:Refresh()
        assert(reads == rows + 1 and updates == paints, "a full layout painted an absent preview")
        for _, on in ipairs({ true, false }) do
            view.hideOutOfStock, view.hideNoCharges, live.empty, last.empty = on, on, on, on
            list:Refresh()
            assert(first.hiddenBy == (on and "empty" or nil) and third.hiddenBy == (on and "charges" or nil))
            assert(first.ruleMark.shown == on and third.ruleMark.shown == on, "a missing preview disabled the list marks")
            assert(reads == rows + 1 and updates == paints, "a rule change redrew an absent preview or rebuilt the list")
        end
    end
    list.ui = attached
    for _, on in ipairs({ true, false }) do
        local rows, paints = reads, updates
        view.hideOutOfStock, view.hideNoCharges, live.empty, last.empty = on, on, on, on
        list:Refresh()
        assert(reads == rows and updates == paints + 1, "two changed reasons must share one preview update")
        list:Refresh()
        assert(reads == rows and updates == paints + 1, "stable tiles repainted the preview")
        assert(first.hiddenBy == (on and "empty" or nil) and third.hiddenBy == (on and "charges" or nil))
        for _, row in ipairs({ first, third }) do
            local indent = on and 18 or 0
            assert(row.ruleMark.shown == on and row.detail.points[1][4] == 46 + indent and row.detail:GetWidth() == list.width - 85 - indent,
                "the eye and the text inset disagree")
        end
        if on then
            assert(first.detail:GetText():find("Not in bags", 1, true) and third.detail:GetText():find("On cooldown", 1, true))
        else
            assert(first.detail:GetText() == label and third.detail:GetText() == other, "the original detail did not return")
        end
        Fire(first, "OnEnter")
        assert((table.concat(tooltip.lines, " "):find(Page.HiddenText("empty"), 1, true) ~= nil) == on, "the list tooltip kept a stale rule")
        Fire(first, "OnLeave")
    end
    list.host:Hide()
    Page.ShortName = previousName
    T.colors.pillBase, T.colors.pillHover = baseColor, hoverColor
    local limit, rows = Config().ess_maxIcons, reads
    Config().ess_maxIcons, view.maxIcons, view.hideOutOfStock, live.empty = 1, 1, true, true
    runtime.editor(true)
    assert(reads == rows + 1 and tile.hiddenBy == "empty" and neighbor.hiddenBy == "cap", "a simultaneous limit change skipped the full layout")
    Config().ess_maxIcons, view.maxIcons, view.hideOutOfStock, live.empty = limit, limit, false, false
    grid:Refresh()
    assert(reads == rows + 2 and not tile.hiddenBy and neighbor.hiddenBy == "ready", "removing the limit did not rebuild the grid")
    S.CooldownManagerEmptyRules, S.CooldownManagerBarEntries = nil, barEntries
    grid:Refresh()
end)() end
assert(grid.count == 3, "tile grid lost its entries")
assert(grid.tiles[2].ruleMark.shown and not grid.tiles[1].ruleMark.shown, "hidden-by-rule entries are not marked")
assert(grid.tiles[2].ruleMark.texture == "Interface\\AddOns\\MSUF_Suite\\Media\\HiddenEye", "compact tiles need the crossed eye")
assert(grid.tiles[3].icon.desaturated and grid.tiles[3].alpha == 0.55, "unlearned entries must be dimmed")
do
    local tex = grid.tiles[3].icon
    assert(tex.snap == nil and tex.snapWrites == nil and tex.bias == nil, "spell tiles keep client sampling")
    assert(tex.uvLeft == .08 and tex.uvRight == .92 and tex.uvTop == .08 and tex.uvBottom == .92, "spell tile crop")
end
local function Lists() return CDM.Codec.DecodeLists(Config().listsData) end

-- Import copies one Blizzard spec's built-in order, keeps Suite custom bars
-- and every other spec, and its complete-list flags survive the codec.
do
    local before = Config().listsData
    Config().listsData = assert(CDM.Codec.EncodeLists({specs={
        [62]={c1={"b2"},ess={"i5512"}},[63]={ess={"b3"}}},
        hidden={[62]={b1=true,s9001=true}}}))
    local personal = Config().listsData
    assert(Page.ImportBlizzardWithUndo())
    local data = Lists()
    assert(table.concat(data.specs[62].ess,",")=="b1" and data.specs[62].c1[1]=="b2"
        and data.specs[63].ess[1]=="b3" and data.replace[62].ess and data.replace[62].bar
        and data.hidden[62].b1==nil and data.hidden[62].s9001==true,
        "Blizzard import must copy only the current spec's built-in bars")
    local profile = assert(Suite.ProfileIO.PrepareTable(Suite.DB,false))
    assert(profile.suite.modules.cooldownManager.listsData==Config().listsData
        and profile.suite.modules.cooldownManager.raidEssentials==true,
        "Suite profile export must carry the imported CDM layout and default choice")
    Page.RunUndo()
    assert(Config().listsData==personal,"Blizzard import Undo must restore the original list")
    Config().listsData=before
end

-- Picker: filter, claim from another bar, keep open, custom IDs.
Fire(grid.plus, "OnClick", "LeftButton")
local pick = assert(Page.picker)
assert(pick.shown and pick.anchor == grid.plus, "picker did not open at the + tile")
local function VisibleRows()
    local out = {}
    for _, row in ipairs(pick.rows) do if row.shown and row.item then out[#out + 1] = row.item end end
    return out
end
-- Interactive rows cover the scroll viewport, so native wheel delivery
-- must be enabled on those rows and forwarded to the current host handler.
do
    local orderCount, viewportHeight = #CATALOG_ORDER, pick.scroll:GetHeight()
    local registerMenu, animateContent = Suite.Skin.RegisterMenu, Suite.Skin.AnimateContent
    local legacyAdoptions, contentAnimations = 0, 0
    Suite.Skin.RegisterMenu = function(frame, moduleID, contentOnly)
        if frame == pick and moduleID == "cdmMenuMotion" and not contentOnly then legacyAdoptions = legacyAdoptions + 1 end
        return registerMenu(frame, moduleID, contentOnly)
    end
    Suite.Skin.AnimateContent = function(frame, token, moduleID)
        if frame == pick.content and moduleID == "cdmMenuMotion" then contentAnimations = contentAnimations + 1 end
        return animateContent(frame, token, moduleID)
    end
    for i = 1, 16 do
        local key = "b" .. (1000 + i)
        CATALOG[key] = { name = "Scroll fixture " .. i, texture = 101, family = 1, known = true }
        CATALOG_ORDER[#CATALOG_ORDER + 1] = key
    end
    pick.scroll:SetHeight(pick:GetHeight() - 66 - 132)
    Page.RebuildPicker()
    local header, row = pick.rows[1], pick.rows[2]
    assert(header.item.kind == "header" and row.item.kind == "entry", "scroll fixture must cover header and entry buttons")
    local function NativeWheel(underMouse, delta)
        if underMouse.mouseWheelEnabled and underMouse:IsVisible() then Fire(underMouse, "OnMouseWheel", delta) end
    end
    local fallback = pick.scroll:GetScript("OnMouseWheel")
    local receiver, delta, firstCalls, secondCalls = nil, nil, 0, 0
    pick.scroll:SetScript("OnMouseWheel", function(frame, value)
        receiver, delta, firstCalls = frame, value, firstCalls + 1
    end)
    NativeWheel(row, -2)
    assert(firstCalls == 1 and receiver == pick.scroll and delta == -2,
        "wheel over an interactive picker row must reach the scroll frame's current handler")
    pick.scroll:SetScript("OnMouseWheel", function(frame, value)
        receiver, delta, secondCalls = frame, value, secondCalls + 1
    end)
    NativeWheel(row, 3)
    NativeWheel(header, -4)
    assert(firstCalls == 1 and secondCalls == 2 and receiver == pick.scroll and delta == -4,
        "picker rows and section headers must follow handler replacements without capturing an old host handler")
    assert(legacyAdoptions == 0 and contentAnimations > 0,
        "picker content animation must not adopt the host scroll frame into a second scroll-motion layer")
    pick.scroll:SetScript("OnMouseWheel", fallback)
    local range = pick.scroll:GetVerticalScrollRange()
    assert(range > 48, "the picker fixture must have real content overflow")
    pick.scroll:SetVerticalScroll(0)
    NativeWheel(row, -1)
    assert(pick.scroll:GetVerticalScroll() == 48, "row wheel must scroll the fallback viewport downward")
    NativeWheel(row, -100)
    assert(pick.scroll:GetVerticalScroll() == range, "row wheel must stop at the last visible picker rows")
    NativeWheel(header, 100)
    assert(pick.scroll:GetVerticalScroll() == 0, "header wheel must stop at the top of the picker")
    pick.scroll:SetVerticalScroll(range)
    pick.search:SetText("   ")
    Fire(pick.search, "OnTextChanged", true)
    assert(pick.scroll:GetVerticalScroll() == range, "an unchanged normalized query must retain the current scroll position")
    local listBeforePick = Config().listsData
    assert(Page.PickItem(row.item), "scroll fixture row must be selectable")
    assert(pick.scroll:GetVerticalScroll() == range, "selecting an entry must retain the current scroll position")
    Config().listsData = listBeforePick
    pick.search:SetText("frost")
    Fire(pick.search, "OnTextChanged", true)
    assert(pick.scroll:GetVerticalScrollRange() == 0 and pick.scroll:GetVerticalScroll() == 0,
        "filtering a bottom-scrolled picker to a short list must return the results into view")
    for i = #CATALOG_ORDER, orderCount + 1, -1 do
        CATALOG[CATALOG_ORDER[i]], CATALOG_ORDER[i] = nil, nil
    end
    pick.scroll:SetHeight(viewportHeight)
    pick.search:SetText("")
    Page.RebuildPicker()
    Suite.Skin.RegisterMenu, Suite.Skin.AnimateContent = registerMenu, animateContent
    M.RequestRefresh()
end
local rows = VisibleRows()
assert(rows[1].kind == "header" and rows[2].key == "b40", "unassigned entries must come first")
local seenTrinket, trinketRows = false, 0
for _, item in ipairs(rows) do
    if item.key == "e13" then
        trinketRows = trinketRows + 1
        seenTrinket = item.text:find("Trinket of Tests", 1, true) ~= nil
    end
end
assert(seenTrinket and trinketRows == 1, "trinket slots must be listed once, under Trinkets and items")
pick.search:SetText("122")
Fire(pick.search, "OnTextChanged", true)
rows = VisibleRows()
assert(#rows == 2 and rows[2].key == "b4", "Blizzard entries must be found by their spell ID")
pick.search:SetText("382440")
Fire(pick.search, "OnTextChanged", true)
rows = VisibleRows()
assert(#rows == 2 and rows[2].key == "b40", "Blizzard entries must be found by their override spell ID")
pick.search:SetText("455110")
Fire(pick.search, "OnTextChanged", true)
rows = VisibleRows()
assert(#rows == 2 and rows[2].key == "b40", "Blizzard entries must be found by their tooltip spell ID")
pick.search:SetText("")
Fire(pick.search, "OnTextChanged", true)
pick.search:SetText("frost")
Fire(pick.search, "OnTextChanged", true)
rows = VisibleRows()
assert(#rows == 3 and rows[1].kind == "header" and rows[2].key == "b4" and rows[3].key == "b2", "search filter failed")
pick.search:SetText("zzz")
Fire(pick.search, "OnTextChanged", true)
assert(#VisibleRows() == 0 and pick.empty.shown, "empty search must say so")
pick.search:SetText("b6")
Fire(pick.search, "OnTextChanged", true)
assert(#VisibleRows() == 2, "entries with a protected name are still found by key")
pick.search:SetText("frost")
Fire(pick.search, "OnTextChanged", true)
local writes, encoded = historyWrites, encodes
local novaRow
for _, row in ipairs(pick.rows) do if row.shown and row.item and row.item.key == "b4" then novaRow = row end end
Fire(novaRow, "OnClick")
assert(historyWrites == writes + 1 and encodes == encoded + 1, "one pick must be one history entry through the codec")
assert(Keys("ess") == "b1,b2,b3,b4" and Keys("uti") == "b5,b6", "picking did not move the spell here")
assert(table.concat(Lists().specs[62].ess, ",") == "b1,b2,b3,b4", "explicit list must keep Blizzard's order first")
assert(pick.shown and pick.note.text == "Moved Frost Nova from Utility cooldowns." and Page.note == pick.note.text,
    "picker must stay open and name the old bar")
assert(novaRow.alpha == 0.45 and novaRow.status.text == "On this bar", "picked row did not grey in place")
Fire(novaRow, "OnClick")
assert(historyWrites == writes + 1, "picking an entry already on the bar must not write")
pick.idBox:SetText("5512")
Fire(pick.idBox, "OnTextChanged", true)
assert(pick.echo.text:find("Healthstone", 1, true) and pick.addB.enabled and not pick.addA.enabled, "item ID echo failed")
Fire(pick.addB, "OnClick")
assert(Keys("ess") == "b1,b2,b3,b4,i5512", "custom item was not added")
pick.idBox:SetText("Fireball")
Fire(pick.idBox, "OnTextChanged", true)
assert(pick.echo.text:find("Spell 133", 1, true) and pick.addA.enabled, "spell name lookup failed")
Fire(pick.addA, "OnClick")
assert(Keys("ess") == "b1,b2,b3,b4,i5512,s133", "custom spell was not added")
-- A spell Blizzard's Cooldown Manager tracks is added as that entry.
local listsBefore = Config().listsData
pick.idBox:SetText("382440")
Fire(pick.idBox, "OnTextChanged", true)
assert(pick.echo.text:find("Blizzard's entry", 1, true) and pick.addA.enabled, "the echo must name Blizzard's entry")
Fire(pick.addA, "OnClick")
assert(Keys("ess") == "b1,b2,b3,b4,i5512,s133,b40", "a tracked spell became a second, custom entry")
pick.idBox:SetText("122")
Fire(pick.idBox, "OnTextChanged", true)
writes = historyWrites
Fire(pick.addA, "OnClick")
assert(historyWrites == writes and pick.note.text:find("already on this bar", 1, true),
    "a tracked spell already on the bar must not be added again")
Config().listsData = listsBefore
pick.idBox:SetText("999999")
Fire(pick.idBox, "OnTextChanged", true)
assert(not pick.addA.enabled and not pick.addB.enabled and pick.echo.textColor[1] == 1, "unknown IDs must be refused")
-- WoW Forever spell ranks (the runtime's S.CooldownManagerSpellRanks): any
-- rank of a spell finds Blizzard's entry of it (Frost Nova rank 3 -> b4,
-- rank 1), by search and by ID; a typed rank of a spell no entry tracks is
-- filed under its family's first rank, so its choices survive a rank-up.
do
    local FROST, STRIKE = { 122, 865, 6131 }, { 1752, 1757 }
    local RANKS = { [122] = FROST, [865] = FROST, [6131] = FROST, [1752] = STRIKE, [1757] = STRIKE }
    SPELLS[865], SPELLS[6131] = { "Frost Nova", 1004 }, { "Frost Nova", 1004 }
    SPELLS[1752], SPELLS[1757] = { "Sinister Strike", 1020 }, { "Sinister Strike", 1020 }
    S.CooldownManagerSpellRanks = function(id)
        local family = RANKS[id]
        return family and family[1] or id, family
    end
    Page.RebuildPicker()
    pick.search:SetText("6131")
    Fire(pick.search, "OnTextChanged", true)
    rows = VisibleRows()
    assert(#rows == 2 and rows[2].key == "b4", "a rank's ID must find Blizzard's entry of its spell")
    pick.search:SetText("")
    Fire(pick.search, "OnTextChanged", true)
    pick.idBox:SetText("6131")
    Fire(pick.idBox, "OnTextChanged", true)
    assert(pick.customBlizzard and pick.customBlizzard.key == "b4" and pick.echo.text:find("Blizzard's entry", 1, true),
        "a typed rank must name Blizzard's entry of its spell")
    writes = historyWrites
    Fire(pick.addA, "OnClick")
    assert(historyWrites == writes and pick.note.text:find("already on this bar", 1, true),
        "a rank of a spell already on the bar must not add a second entry")
    pick.idBox:SetText("1757")
    Fire(pick.idBox, "OnTextChanged", true)
    assert(pick.customBlizzard == nil and pick.customSpell == 1752 and pick.echo.text:find("Spell 1757", 1, true),
        "a typed rank keeps its echo and files the family's first rank")
    Fire(pick.addA, "OnClick")
    assert(Keys("ess") == "b1,b2,b3,b4,i5512,s133,s1752", "a custom rank must be added under its first rank")
    Config().listsData = listsBefore
    S.CooldownManagerSpellRanks = nil
    SPELLS[865], SPELLS[6131], SPELLS[1752], SPELLS[1757] = nil, nil, nil, nil
    Page.RebuildPicker()
    pick.idBox:SetText("")
    Fire(pick.idBox, "OnTextChanged", true)
end
-- Totem slots and equipment (the Totems and Trinkets and items sections of
-- a cooldown bar): one row adds every totem slot at once and one row per
-- slot names the totem in it (the runtime's slot name first, S.CooldownManagerSlotLabel);
-- the totem rows come after Blizzard's cooldowns, before the equipment.
-- Besides both trinkets, every equipped slot whose item has a use spell or
-- a "Use:" line (an engineering tinker) is offered; other gear stays out,
-- and a slot's answer is read once while the picker stays open. A
-- character without totem slots has no totem section.
do
    local totems = { [1] = { true, "Searing Totem", 0, 60, 4444 } }
    GetTotemDuration = function() return {} end
    GetNumTotemSlots = function() return 4 end
    GetTotemInfo = function(slot)
        local totem = totems[slot]
        if totem then return totem[1], totem[2], totem[3], totem[4], totem[5] end
        return false, "", 0, 0, 0
    end
    S.CooldownManagerSlotLabel = function(key) return key == "t2" and "Earth totem" or nil end
    ITEM_SPELL_TRIGGER_ONUSE = "Use:"
    local tips, reads = { [10] = { lines = { { leftText = "Rocket Gloves" }, { leftText = "Use: Fire a rocket." } } },
        [6] = { lines = { { leftText = "Plain Belt" }, { leftText = "Equip: Nothing." } } } }, 0
    C_TooltipInfo = { GetInventoryItem = function(_, slot) reads = reads + 1 return tips[slot] end }
    local equipped = { [13] = 9001, [10] = 9010, [1] = 9011, [6] = 9012 }
    local names = { [9010] = "Rocket Gloves", [9011] = "Helm of Use", [9012] = "Plain Belt" }
    local getID, getSpell, getName = GetInventoryItemID, C_Item.GetItemSpell, C_Item.GetItemNameByID
    GetInventoryItemID = function(_, slot) return equipped[slot] end
    C_Item.GetItemSpell = function(id) if id == 9011 then return "Use", 70011 end return getSpell(id) end
    C_Item.GetItemNameByID = function(id) return names[id] or getName(id) end
    local function Rows()
        local byKey, order = {}, {}
        for i = 1, pick.count do
            local item = pick.items[i]
            if item.key then byKey[item.key], order[item.key] = item, i end
        end
        return byKey, order
    end
    Page.RebuildPicker()
    local byKey, order = Rows()
    local all = byKey.totems
    assert(all and all.kind == "group" and table.concat(all.keys, ",") == "t1,t2,t3,t4" and all.count == 4 and not all.slot,
        "one row adds all four totem slots")
    assert(byKey.t1.text == "Totem slot 1: Searing Totem" and byKey.t1.texture == 4444 and byKey.t1.family == 1,
        "an occupied slot names and shows its totem")
    assert(byKey.t2.text == "Earth totem" and byKey.t2.texture == 136099 and byKey.t4.text == "Totem slot 4",
        "an empty slot shows the runtime's name of the slot and the totem icon")
    assert(order.b1 < order.totems and order.t4 < order.e13, "totems sit between Blizzard's cooldowns and the equipment")
    assert(byKey.e1 and byKey.e1.text == "Equipment slot 1: Helm of Use", "an item with a use spell is offered")
    assert(byKey.e10 and byKey.e10.text == "Equipment slot 10: Rocket Gloves", "an item with a Use: line is offered")
    assert(byKey.e13 and byKey.e14 and not byKey.e6 and not byKey.e2, "trinkets always, gear without a use never")
    local before = reads
    L["All totem slots"] = "Все ячейки тотемов"
    Page.RebuildPicker()
    L["All totem slots"] = nil
    assert(reads == before, "a slot's use is read once while the picker stays open")
    pick.search:SetText("все ЯЧЕЙКИ")
    Fire(pick.search, "OnTextChanged", true)
    local matches = {}
    for _, item in ipairs(VisibleRows()) do if item.key then matches[#matches + 1] = item.key end end
    assert(table.concat(matches, ",") == "totems", "the localized totem group must match mixed case")
    pick.search:SetText("totem")
    Fire(pick.search, "OnTextChanged", true)
    local found = {}
    for _, item in ipairs(VisibleRows()) do found[item.key or item.text] = true end
    assert(found.totems and found.t1 and found.t2 and found.t3 and found.t4, "the word totem finds every totem row")
    pick.search:SetText("")
    Fire(pick.search, "OnTextChanged", true)
    local listed = Config().listsData
    assert(Page.PickItem(all), "the totem group adds")
    assert(Keys("ess"):sub(-12) == ",t1,t2,t3,t4", "every totem slot joins the bar: " .. Keys("ess"))
    byKey = Rows()
    assert(byKey.totems.count == 0 and byKey.totems.slot == "ess" and byKey.t3.slot == "ess", "the bar holds every slot now")
    Config().listsData = listed
    GetNumTotemSlots = function() return 0 end
    Page.RebuildPicker()
    byKey = Rows()
    assert(not byKey.totems and not byKey.t1 and byKey.e1, "no totem slots, no totem section")
    GetTotemDuration, GetTotemInfo, S.CooldownManagerSlotLabel, ITEM_SPELL_TRIGGER_ONUSE, C_TooltipInfo = nil, nil, nil, nil, nil
    GetInventoryItemID, C_Item.GetItemSpell, C_Item.GetItemNameByID = getID, getSpell, getName
    Page.RebuildPicker()
end
local ok, reason = Page.AddEntry("ess", "a1459", 2)
assert(not ok and reason == "That bar shows cooldowns.", "wrong family must be refused")
Fire(pick.close, "OnClick")
assert(not pick.shown, "picker close failed")

-- Middle-click removes with an undo line that clears itself.
writes, encoded = historyWrites, encodes
Click(grid.tiles[1], "MiddleButton")
assert(historyWrites == writes + 1 and encodes == encoded + 1 and Keys("ess") == "b2,b3,b4,i5512,s133", "middle-click remove failed")
assert(Lists().hidden[62].b1, "removed Blizzard entries are hidden for the specialization")
assert(Page.undo and PendingTasks() == 1 and ui.PaintNote and Page.note == "Removed Fireball.", "undo line missing")
Click(grid.plus, "LeftButton")
local removedRow
for _, row in ipairs(pick.rows) do if row.shown and row.item and row.item.key == "b1" then removedRow = row end end
assert(removedRow and removedRow.status.text == "Removed" and VisibleRows()[2].key == "b1", "removed spells must be listed first and marked")
Fire(pick.close, "OnClick")
Page.RunUndo()
assert(Keys("ess") == "b1,b2,b3,b4,i5512,s133" and historyWrites == writes + 2 and PendingTasks() == 0, "undo failed")
Click(grid.tiles[6], "MiddleButton")
assert(Keys("ess") == "b1,b2,b3,b4,i5512", "custom entries leave the list")
assert(not (Lists().hidden[62] or {}).s133, "custom entries are never hidden")
-- Right-click: copy and paste options, duplicate, delete one entry.
do
    local listed, options = Config().listsData, Config().spellsData
    local function Menu(key)
        lastDropdown = nil
        Click(grid:Tile(key), "RightButton")
        local values = {}
        for i, item in ipairs(assert(lastDropdown, "no menu for " .. key).values) do values[i] = item.value end
        return table.concat(values, ","), lastDropdown.onSelect
    end
    assert(Page.SetSpellField("b1", "glowStyle", 2) and Page.SetSpellField("b1", "ttsText", "Mine") and Page.SetSpellField("b1", "formRule", 1)
        and Page.SetSpellField("b2", "ttsText", "Other") and Page.SetSpellField("b2", "desat", 1) and Page.SetSpellField("b2", "icon", 7))
    local menu, pick = Menu("b1")
    assert(menu == "copy,duplicate,delete", "menu before a copy: " .. menu)
    pick("copy")
    menu = Menu("b1")
    assert(menu == "copy,bar,duplicate,delete", "a spell is not pasted on itself: " .. menu)
    menu, pick = Menu("b2")
    assert(menu == "copy,paste,bar,duplicate,delete", "menu after a copy: " .. menu)
    local before, steps = Config().spellsData, historyWrites
    pick("paste")
    local fields = Page.OwnSpellFields("b2")
    assert(fields.glowStyle == 2 and fields.formRule == 1 and fields.desat == nil and fields.ttsText == "Other" and fields.icon == 7
        and historyWrites == steps + 1, "a paste takes the look and keeps what belongs to the spell, as one history entry")
    Page.RunUndo()
    assert(Config().spellsData == before, "paste undo")
    -- A paste into this specialization matches the copied spell there, over what all specializations share.
    assert(Page.SetSpellField("b3", "glowStyle", 4) and Page.SetSpellField("b3", "readyGlow", true) and Page.SetSpellField("b3", "sound", "kit:1")
        and Page.SetSpellField("b3", "castUnit", 2))
    before = Config().spellsData
    menu, pick = Menu("b4")
    pick("copy")
    Page.spellSpecScope = true
    menu, pick = Menu("b3")
    pick("paste")
    fields = Page.OwnSpellFields("b3")
    assert(fields.glowStyle == 0 and fields.readyGlow == (Config().ess_readyGlow == true) and fields.sound == "", "the paste inherits the shared look")
    assert(fields.castUnit == nil and Page.SpellField("b3", "castUnit") == 2, "a paste changes what the spell watches")
    Page.spellSpecScope = false
    picker.set("buf")
    M.RequestRefresh()
    local first, second = grid.tiles[1].key, grid.tiles[2].key
    assert(Page.SetSpellField(second, "actionGlowRequireSpell", 133) and Page.SetSpellField(second, "glowWithout", true)
        and Page.SetSpellField(first, "glowStyle", 2))
    menu, pick = Menu(first)
    pick("copy")
    menu, pick = Menu(second)
    pick("paste")
    fields = Page.OwnSpellFields(second)
    assert(fields.glowStyle == 2 and fields.actionGlowRequireSpell == 133 and fields.glowWithout == true, "a paste turns a missing buff into a required one")
    picker.set("ess")
    M.RequestRefresh()
    Page.spellSpecScope = true
    -- Copied under "all specializations": not what this specialization alone sets.
    assert(Page.SetSpellField("b4", "glowStyle", 5))
    Page.spellSpecScope = false
    menu, pick = Menu("b4")
    pick("copy")
    menu, pick = Menu("b2")
    pick("paste")
    assert((Page.OwnSpellFields("b2") or {}).glowStyle == nil, "the shared paste took this specialization's choice")
    Config().spellsData = before
    -- A menu kept open does nothing once the specialization, scope or profile is another one.
    menu, pick = Menu("b2")
    Page.spellSpecScope = true
    pick("duplicate")
    Page.spellSpecScope = false
    local Spec = Page.Spec
    Page.Spec = function() return 63 end
    pick("duplicate")
    pick("delete")
    Page.Spec = Spec
    assert(Config().listsData == listed and Config().spellsData == before, "a stale menu edited another specialization")
    menu, pick = Menu("b1")
    pick("copy")
    menu, pick = Menu("i5512")
    pick("paste")
    assert(Page.OwnSpellFields("i5512").glowStyle == 2, "items take the options they have")
    menu, pick = Menu("b1")
    before, steps = Config().spellsData, historyWrites
    pick("bar")
    assert(historyWrites == steps + 1, "the whole bar is one history entry")
    for _, key in ipairs({ "b2", "b3", "b4", "i5512" }) do assert(Page.OwnSpellFields(key).glowStyle == 2, "the whole bar: " .. key) end
    assert(Page.OwnSpellFields("b1").ttsText == "Mine" and Page.OwnSpellFields("b3").ttsText == nil, "texts stay with their spell")
    Page.RunUndo()
    assert(Config().spellsData == before, "one undo takes the paste off the whole bar")
    menu, pick = Menu("b2")
    pick("duplicate")
    assert(Keys("ess"):find("b1,b2,b02,b3", 1, true) and Page.OwnSpellFields("b02").icon == 7, "a duplicate follows its original: " .. Keys("ess"))
    menu, pick = Menu("b02")
    pick("delete")
    assert(Keys("ess"):find("b1,b2,b3", 1, true) and not Page.OwnSpellFields("b02") and Page.OwnSpellFields("b2"),
        "delete takes this entry only: " .. Keys("ess"))
    Page.RunUndo()
    assert(Keys("ess"):find("b2,b02", 1, true) and Page.OwnSpellFields("b02").icon == 7, "undo brings the duplicate and its options back")
    combat, lastDropdown = true, nil
    Click(grid:Tile("b2"), "RightButton")
    assert(lastDropdown == nil, "no menu in combat")
    combat = false
    Config().listsData, Config().spellsData = listed, options
    Page.ClearNote()
    M.RequestRefresh()
end
-- Under the spell grid: a spell-option search says what to click next, and
-- a catalog the game has not sent yet is not an empty selection.
do
    local note, hint = Page.note, Page.searchSpellHint
    Page.note, Page.searchSpellHint = nil, "Click a spell to change Sound when lost."
    ui.PaintNote()
    assert(ui.note.text == "Click a spell to change Sound when lost.", "the search hint must show under the spell grid")
    Page.searchSpellHint = nil
    ui.PaintNote()
    assert(ui.note.text == "", "a used search hint must leave the grid note")
    Page.note, Page.searchSpellHint = note, hint
    ui.PaintNote()
    local entries, unavailable = Page.Entries, Page.CatalogUnavailable
    Page.Entries = function() return {} end
    Page.CatalogUnavailable = function() return "The cooldown catalog is not available yet." end
    grid.valid = false
    grid:Refresh()
    assert(grid.message.shown and grid.message.text == "The cooldown catalog is not available yet.",
        "a missing catalog must not read as an empty bar")
    Page.CatalogUnavailable = function() return nil end
    grid.valid = false
    grid:Refresh()
    assert(grid.message.text == "No spells yet. Click + to add some.", "an empty bar keeps its own message")
    Page.Entries, Page.CatalogUnavailable = entries, unavailable
    grid.valid = false
    grid:Refresh()
end

-- The list menu explains each operation and preserves one history entry per gesture.
do
    local actions = assert(registered["menu2." .. PAGE .. ".cooldownManager.spells.actions"])
    local function Item(value)
        Click(actions, "LeftButton")
        assert(lastDropdown.owner == actions, "list actions used the wrong anchor")
        for _, row in ipairs(lastDropdown.values) do if row.value == value then return row end end
        error("missing list action: " .. value)
    end
    local function Pick(value)
        assert(not Item(value).disabled, "list action is disabled: " .. value)
        lastDropdown.onSelect(value)
    end
    assert(Page.ClearLabel("uti") == "Restore spec defaults"
        and Page.ClearLabel("buf") == "Restore spec defaults"
        and Page.ClearLabel("bar") == "Restore spec defaults", "spec profile reset labels")
    Config().raidEssentials = false
    assert(Page.ClearLabel("uti") == "Reset to Blizzard's list", "native reset label")
    Config().raidEssentials = true
    M.RequestRefresh()
    local clear = Item("clear")
    assert(clear.text == "Restore raid essentials" and not clear.disabled and not Item("copy").disabled
        and Item("restore").disabled, "list actions on a built-in bar")
    assert(clear.tooltip:find("other bars", 1, true), "the reset must say what it drops")
    local listsNow = Config().listsData
    local writes = historyWrites
    local asked = #questions
    Pick("clear")
    assert(#questions == asked + 1 and questions[#questions]
        == "Replace the spells of Essential cooldowns with the raid essentials for this specialization?" and Asked("Replace"),
        "replacing an edited list must ask first and name what is lost")
    assert(not (Lists().specs[62] and Lists().specs[62].ess) and historyWrites == writes + 1
        and Page.note == "Essential cooldowns is back to its raid essentials." and Page.undo, "restore raid essentials")
    Page.RunUndo()
    assert(Config().listsData == listsNow and Keys("ess") == "b1,b2,b3,b4,i5512" and historyWrites == writes + 2,
        "undo did not bring the bar's list back")
    -- Removed Blizzard entries come back as one gesture, with Undo.
    assert(Page.RemoveEntry("ess", "b2"))
    local hiddenNow = Config().listsData
    M.RequestRefresh()
    local restore = Item("restore")
    assert(not restore.disabled and restore.text == "Restore removed spells from all bars (1)", "restore count")
    Pick("restore")
    assert(questions[#questions] == "Bring back the spells you removed from the built-in bars for this specialization (1)?"
        and Asked("Restore"), "bringing removed spells back must ask first")
    assert(not Lists().hidden[62] and Page.note == "Brought back the removed spells (1)." and Page.undo, "show removed spells")
    Page.RunUndo()
    assert(Config().listsData == hiddenNow, "undo did not hide the spells again")
    Config().listsData = listsNow
    -- The player's own entries go to the same bar in the other specializations.
    assert(Item("copy").tooltip:find("other specializations", 1, true), "the copy must say what it copies")
    writes = historyWrites
    Pick("copy")
    assert(Lists().specs[63].ess[1] == "i5512" and Lists().specs[64].ess[1] == "i5512" and #Lists().specs[63].ess == 1
        and historyWrites == writes + 1 and Page.note == "Copied 2 entries to 2 other specializations.", "copy the bar's list")
    Pick("copy")
    assert(historyWrites == writes + 1 and Page.note == "Your other specializations have them already." and not Page.undo,
        "a second copy must change nothing")
    Config().listsData = listsNow
    picker.set("uti")
    M.RequestRefresh()
    assert(Item("copy").disabled, "a bar without entries of your own has nothing to copy")
    picker.set("c3")
    M.RequestRefresh()
    assert(Item("clear").text == "Remove all spells", "custom bars empty their list")
    picker.set("def")
    M.RequestRefresh()
    assert(Item("clear").text == "Restore default spells", "Defensives go back to their preset")
    picker.set("ess")
    Page.ClearNote()
    M.RequestRefresh()
end

-- Drag: insert after the hovered tile's right half.
local host = grid.host
cursorX, cursorY = 100, 100
Fire(grid.tiles[1], "OnMouseDown", "LeftButton")
assert(host.scripts.OnUpdate, "drag did not arm")
cursorX = 101
Fire(host, "OnUpdate", 0.01)
assert(not grid.dragTile, "drag started below the 3 px threshold")
cursorX = 140
grid.tiles[3].mouseOver, grid.tiles[3].left, grid.tiles[3].width = true, 120, 36
Fire(host, "OnUpdate", 0.01)
assert(grid.dragTile == grid.tiles[1] and grid.marker.shown and grid.dropAfter, "drag target not found")
writes = historyWrites
Fire(grid.tiles[1], "OnMouseUp", "LeftButton")
grid.tiles[3].mouseOver = false
assert(Keys("ess") == "b2,b3,b1,b4,i5512" and historyWrites == writes + 1, "reorder failed")
assert(host.scripts.OnUpdate == nil and not Page.ghost.shown and not grid.marker.shown, "drag left its OnUpdate running")
Fire(grid.tiles[1], "OnClick", "LeftButton")
assert(not (Page.popover and Page.popover.shown), "the click that ends a drag must not open the popover")
-- Drop onto a bar chip moves the entry; wrong families are refused.
Fire(grid.tiles[4], "OnMouseDown", "LeftButton")
cursorX = 200
ui.chips.uti.mouseOver = true
Fire(host, "OnUpdate", 0.01)
assert(grid.dropSlot == "uti" and ui.chips.uti.drop.shown, "chip drop target not highlighted")
Fire(grid.tiles[4], "OnMouseUp", "LeftButton")
ui.chips.uti.mouseOver = false
assert(Keys("uti") == "b5,b6,b4" and Keys("ess") == "b2,b3,b1,i5512", "drop on a bar chip did not move the spell")
assert(Page.note == "Moved Frost Nova to Utility cooldowns.", "move note missing")
cursorX = 100
Fire(grid.tiles[1], "OnMouseDown", "LeftButton")
cursorX = 200
ui.chips.buf.mouseOver = true
Fire(host, "OnUpdate", 0.01)
Fire(grid.tiles[1], "OnMouseUp", "LeftButton")
ui.chips.buf.mouseOver = false
assert(Page.noteError and Page.note == "That bar shows buffs." and Keys("buf") == "b10,b11", "cooldown dropped on a buff bar")

------------------------------------------------------------------ per-spell popover
-- Rows made on the first open or search join the list first.
Page.CompleteFields()
local fieldRows = {}
for _, field in ipairs(Page.FIELDS) do
    assert(CDM.SPELL_FIELDS[field.key], "popover row for an unknown spell field: " .. field.key)
    fieldRows[field.key] = true
    -- A row may also hold a second field (the stack color beside its threshold).
    if field.color then
        assert(CDM.SPELL_FIELDS[field.color] and not fieldRows[field.color], "bad companion field " .. field.color)
        fieldRows[field.color] = true
    end
end
for field in pairs(CDM.SPELL_FIELDS) do assert(fieldRows[field], "no popover row for spell field " .. field) end
local tile = grid.tiles[1]
-- The host owns the popover's scrolling and its easing: the skin adopts the
-- authored content only (no second scroll-motion layer), and every control
-- that covers the viewport hands the wheel to the scroll frame's current
-- handler instead of swallowing it.
do
    local registerMenu, adoptions = Suite.Skin.RegisterMenu, {}
    Suite.Skin.RegisterMenu = function(frame, moduleID, contentOnly)
        if moduleID == "cdmMenuMotion" then adoptions[#adoptions + 1] = contentOnly == true end
        return registerMenu(frame, moduleID, contentOnly)
    end
    Click(tile, "LeftButton")
    Suite.Skin.RegisterMenu = registerMenu
    assert(#adoptions == 1 and adoptions[1], "the popover must not adopt the host scroll frame into a second scroll-motion layer")
end
local pop = assert(Page.popover)
assert(pop.shown and pop.key == "b2" and pop.anchor == tile, "popover did not open on the tile")
assert(pop.pages.display:IsShown() and not pop.pages.glow:IsShown() and pop.tabs.display.underline:IsShown())
assert(pop.rows.timeText.parent == pop.pages.quick and pop.rows.readyGlow.parent == pop.pages.quick)
Fire(pop.tabs.glow, "OnClick")
assert(pop.pages.glow:IsShown() and not pop.pages.display:IsShown() and pop.rows.glowStyle.parent == pop.pages.glow)
do
    local fallback, received = pop.scroll:GetScript("OnMouseWheel"), {}
    pop.scroll:SetScript("OnMouseWheel", function(frame, delta) received[#received + 1] = frame == pop.scroll and delta end)
    local rows = pop.rows
    local controls = { rows.readyGlow.tip, rows.readyGlow.on, rows.readyGlow.off, rows.readyGlow.reset, rows.glowStyle.choice,
        rows.readyAlpha.minus, rows.readyAlpha.value, rows.readyAlpha.plus, rows.glowColor.swatches[1], rows.icon.edit,
        rows.sound.choice, rows.sound.play }
    for i, control in ipairs(controls) do
        assert(control.mouseWheelEnabled, "popover control " .. i .. " swallows the wheel")
        Fire(control, "OnMouseWheel", -1)
    end
    assert(#received == #controls and received[1] == -1 and received[#controls] == -1,
        "popover controls must hand the wheel to the scroll frame's current handler")
    pop.scroll:SetScript("OnMouseWheel", fallback)
end
assert(pop.rows.readyGlow.shown and not pop.rows.auraGlow and not pop.rows.lossSound, "popover rows must follow the entry family")
assert(not pop.hasAura and not pop.rows.stackGlow and not pop.rows.stackColorAt and not pop.rows.auraUnit,
    "a cooldown without a buff has no stack options and no Track on")
-- The scrolling tab has less space than the pinned quick settings.
local resetLeft = pop.rows.glowStyle.reset.parent.width - pop.rows.glowStyle.reset.width
assert(Page.POP_X + pop.rows.glowStyle.choice.width <= resetLeft
    and Page.POP_X + pop.rows.sound.choice.width + 2 + pop.rows.sound.play.width <= resetLeft, "a control runs under the reset button")
local lastSwatch = pop.rows.glowColor.swatches[#pop.rows.glowColor.swatches]
assert(lastSwatch.points[1][4] + lastSwatch.width <= resetLeft, "color swatches run under the reset button")
writes = historyWrites
Fire(pop.rows.readyGlow.on, "OnClick")
assert(Page.SpellField("b2", "readyGlow") == true and historyWrites == writes + 1, "per-spell toggle failed")
assert(pop.rows.readyGlow.reset.shown and pop.rows.readyGlow.label.textColor[1] == 0.2, "customised row has no accent and reset")
assert(tile.mark.shown, "tile does not mark per-spell options")
assert(pop.rows.readyResources.on.enabled, "a spell with a ready glow can require resources")
Fire(pop.rows.readyGlow.off, "OnClick")
assert(Page.SpellField("b2", "readyGlow") == false, "explicit off failed")
Fire(pop.rows.readyGlow.reset, "OnClick")
assert(Page.SpellField("b2", "readyGlow") == nil and not pop.rows.readyGlow.reset.shown, "row reset failed")
do
    local stage, key, slot, style
    S.CooldownManagerPreviewGlow = function(parent, bar, spell, value)
        stage, slot, key, style = parent, bar, spell, value
    end
    local saved, before = Config().spellsData, historyWrites
    local choice = pop.rows.glowStyle.choice
    Fire(choice, "OnClick")
    assert(lastDropdown and lastDropdown.owner == choice, "glow style list did not open")
    local focus = assert(choice._msuf2DropdownFocus, "the glow dropdown must preview its focused row")
    for i, item in ipairs(lastDropdown.values) do
        focus(item)
        assert(stage == Page.ui.stage and slot == pop.slot and key == pop.key and style == i - 1, "wrong sample or style")
    end
    focus(nil, true)
    assert(style == nil, "leaving the row must restore the preview")
    focus(lastDropdown.values[4])
    focus(nil)
    assert(style == nil and Config().spellsData == saved and historyWrites == before, "browsing committed a spell option")
    focus(lastDropdown.values[6])
    lastDropdown.onSelect(2)
    assert(style == nil and historyWrites == before + 1, "a pick must end the sample and write once")
    S.CooldownManagerPreviewGlow = nil
end
assert(Page.SpellField("b2", "glowStyle") == 2, "glow style failed")
Fire(pop.rows.readyAlpha.minus, "OnClick")
assert(Page.SpellField("b2", "readyAlpha") == 99, "stepper must start from the bar value in single steps")
IsShiftKeyDown = function() return true end
Fire(pop.rows.readyAlpha.minus, "OnClick")
assert(Page.SpellField("b2", "readyAlpha") == 94, "Shift stepper must move by five")
IsShiftKeyDown = NoKey
IsControlKeyDown = function() return true end
Fire(pop.rows.readyAlpha.minus, "OnClick")
assert(Page.SpellField("b2", "readyAlpha") == 84, "Ctrl stepper must move by ten")
IsControlKeyDown = NoKey
Fire(pop.rows.glowColor.swatches[3], "OnClick")
assert(Page.SpellField("b2", "glowColor") == "ff4d4d", "color swatch failed")
Fire(pop.rows.icon.edit, "OnEnterPressed")
assert(Page.SpellField("b2", "icon") == nil, "empty icon field must not write")
pop.rows.icon.edit:SetText("12345")
Fire(pop.rows.icon.edit, "OnEnterPressed")
assert(Page.SpellField("b2", "icon") == 12345, "custom icon failed")
-- Sound picker: None, Blizzard's Cooldown Manager sounds by category, then
-- the LSM list; filter, play, pick.
local settingsToggles = toggledBlizzard
Fire(pop.rows.sound.choice, "OnClick")
local sounds = assert(Page.soundPicker)
-- Blizzard's list is read once per data table and kept.
local kits = assert(Page.BlizzardSounds(), "Blizzard's sound list missing")
local firstGroup = kits.groups[1]
assert(#kits.groups == 3 and Page.BlizzardSounds() == kits and kits.groups[1] == firstGroup,
    "Blizzard's sound list must be built once per data table")
assert(sounds.shown and pop.shown, "sound picker must open above the popover")
local function SoundRows()
    local out, texts = {}, {}
    for _, row in ipairs(sounds.rows) do
        if row.shown and row.item then out[#out + 1] = row; texts[#texts + 1] = row.text.text end
    end
    return out, table.concat(texts, "|")
end
local function FilterSounds(text)
    sounds.search:SetText(text)
    Fire(sounds.search, "OnTextChanged", true)
    return SoundRows()
end
local listed, listText = SoundRows()
do
    local fallback, received = sounds.scroll:GetScript("OnMouseWheel"), 0
    sounds.scroll:SetScript("OnMouseWheel", function(frame, delta)
        if frame == sounds.scroll and delta == 2 then received = received + 1 end
    end)
    Fire(listed[4], "OnMouseWheel", 2)
    Fire(listed[4].play, "OnMouseWheel", 2)
    assert(listed[4].mouseWheelEnabled and listed[4].play.mouseWheelEnabled and received == 2,
        "sound rows and their Play buttons must hand the wheel to the scroll frame's current handler")
    sounds.scroll:SetScript("OnMouseWheel", fallback)
end
assert(listText == "None|Blizzard Cooldown Manager|Animal sounds|Cat|Chicken|War 2|Abstract Whoosh Écho|Category 9|"
    .. "Sound kit 353392|Shared media|Boom|Bell|Chime", "sound list order: " .. listText)
assert(listed[2].item.header == 1 and listed[3].item.header == 2 and not listed[2].play.shown and not listed[3].play.shown
    and listed[4].play.shown and not listed[1].play.shown, "headers and None have no Play button")
assert(listed[2].text.textColor[1] == 0.2 and listed[3].text.textColor[1] == 0.5, "section and category headers are styled")
assert(listed[4].item.value == "kit:316401" and listed[9].item.value == "kit:353392", "Blizzard sounds are kit values")
Fire(listed[3], "OnClick")
assert(sounds.shown and Page.SpellField("b2", "sound") == nil, "a header is not a sound")
Fire(listed[4].play, "OnClick")
assert(runtime.played[#runtime.played] == "kit:316401", "Blizzard sound preview must play the kit through the runtime")
local _, found = FilterSounds("animal")
assert(found == "Blizzard Cooldown Manager|Animal sounds|Cat|Chicken", "a category name must find its sounds: " .. found)
_, found = FilterSounds("whoosh")
assert(found == "Blizzard Cooldown Manager|War 2|Abstract Whoosh Écho", "Blizzard sounds must be found by name: " .. found)
_, found = FilterSounds("éCHO")
assert(found == "Blizzard Cooldown Manager|War 2|Abstract Whoosh Écho", "accented sound name lost: " .. found)
_, found = FilterSounds("zzz")
assert(found == "", "headers without a match must hide")
listed = FilterSounds("be")
local bell = listed[2]
assert(#listed == 2 and listed[1].item.header == 1 and bell.item.value == "lsm:Bell", "sound filter failed")
Fire(bell.play, "OnClick")
assert(runtime.played[#runtime.played] == "lsm:Bell", "sound preview failed")
Fire(bell, "OnClick")
assert(Page.SpellField("b2", "sound") == "lsm:Bell" and not sounds.shown, "sound pick failed")
Fire(pop.rows.sound.play, "OnClick")
assert(runtime.played[#runtime.played] == "lsm:Bell", "row play button failed")
-- A Blizzard sound shows its name; reopened, it is marked in its category
-- and not listed a second time. Reopening reuses the pooled rows and items.
local soundFrames, soundItems = #frames, sounds.items
Fire(pop.rows.sound.choice, "OnClick")
listed = FilterSounds("chick")
Fire(listed[3], "OnClick")
assert(Page.SpellField("b2", "sound") == "kit:316406" and pop.rows.sound.choice.text == "Chicken", "Blizzard sound pick failed")
Fire(pop.rows.sound.choice, "OnClick")
listed, listText = SoundRows()
assert(listText:find("^None|Blizzard Cooldown Manager|") and listed[5].item.value == "kit:316406"
    and listed[5].text.textColor[1] == 0.2 and listed[4].text.textColor[1] == 1, "the current Blizzard sound is not marked")
assert(#frames == soundFrames and sounds.items == soundItems and Page.BlizzardSounds() == kits,
    "reopening the sound picker must reuse its rows, items and Blizzard's list")
Fire(sounds.close, "OnClick")
assert(toggledBlizzard == settingsToggles, "the sound picker must never drive Blizzard's settings panel")
writes = historyWrites
assert(pop.reset.enabled and pop.actions[3] == pop.reset and pop.reset.icon.texture)
Fire(pop.reset, "OnEnter")
assert(tooltip.owner == pop.reset and tooltip.text == "Reset this spell")
Fire(pop.reset, "OnLeave")
Fire(pop.reset, "OnClick")
assert(Page.SpellOverrides().e.b2 == nil and historyWrites == writes + 1, "reset spell failed")
-- Countdown stays pinned. Reset and the Default choices on the other
-- text rows restore inheritance without changing the stored 2/3 values.
do
    Fire(pop.tabs.display, "OnClick")
    local countdown, charges, top = pop.rows.timeText, pop.rows.stackText, pop.rows.textTop
    assert(countdown and countdown.shown and charges.shown and top.shown, "cooldowns offer the text rows")
    assert(countdown.label.text == "Show countdown" and charges.label.text == "Charges" and top.label.text == "Text on top",
        "text row labels of a cooldown")
    assert(countdown.field.section.tab == "quick" and charges.field.section == top.field.section
        and top.points[1][5] == charges.points[1][5] - 26 and pop.rows.threshold.points[1][5] == top.points[1][5] - 26,
        "Countdown stays fixed above the tab and the other text controls stay together")
    assert(countdown.on.active and charges.choice.text == "Show" and top.choice.text == "Stacks"
        and not countdown.reset.shown, "text rows follow the bar and say how")
    for _, row in ipairs({ charges, top }) do
        assert(Page.POP_X + row.choice.width <= resetLeft, "a text choice runs under the reset button")
        local menu = {}
        for i, item in ipairs(row.field.menu) do menu[i] = item.value .. "=" .. item.text end
        assert(menu[1] == "0=Default" and #menu == 3, "text rows start with Default: " .. table.concat(menu, ","))
    end
    writes = historyWrites
    Fire(top.choice, "OnClick")
    lastDropdown.onSelect(3)
    assert(Page.SpellField("b2", "textTop") == 3 and top.choice.text == "Countdown", "Text on top: Countdown failed")
    Fire(countdown.off, "OnClick")
    assert(Page.SpellField("b2", "timeText") == 3 and countdown.off.active and countdown.reset.shown
        and countdown.label.textColor[1] == 0.2 and historyWrites == writes + 2, "Countdown: Hide failed")
    assert(not top.choice.enabled and top.alpha < 1 and top.reset.shown and not pop.rows.threshold.value.enabled
        and not pop.rows.threshold.swatch.enabled and not pop.rows.tenthsSeconds.plus.enabled and charges.choice.shown ~= false,
        "hiding countdown greys only its dependents and keeps reset")
    Fire(charges.choice, "OnClick")
    lastDropdown.onSelect(2)
    assert(Page.SpellField("b2", "stackText") == 2 and charges.choice.text == "Show" and historyWrites == writes + 3,
        "Charges: Show failed")
    lastDropdown.onSelect(0)
    assert(Page.SpellField("b2", "stackText") == nil and charges.choice.text == "Show" and not charges.reset.shown,
        "Default must clear the field")
    -- The bar's own choice shows through while the spell follows it.
    Config().ess_cdText, Config().ess_textTop = false, 2
    Fire(countdown.reset, "OnClick")
    assert(Page.SpellField("b2", "timeText") == nil and countdown.off.active, "the countdown hint must follow the bar")
    Fire(top.reset, "OnClick")
    assert(top.choice.text == "Countdown", "Text on top must name the bar's choice")
    Config().ess_cdText, Config().ess_textTop = true, 1
    M.RequestRefresh()
    assert(countdown.on.active and Page.SpellOverrides().e.b2 == nil, "text rows did not follow the bar back")
    assert(top.choice.enabled and top.alpha == 1 and pop.rows.threshold.swatch.enabled and pop.rows.tenthsSeconds.plus.enabled)
    -- Values outside the contract are refused.
    assert(not Page.SetSpellField("b2", "timeText", 0) and not Page.SetSpellField("b2", "textTop", 4)
        and not Page.SetSpellField("b2", "stackText", 1.5), "a text row stored an invalid value")
    -- Every label explains its row; the hint of rows without a bar setting is right.
    Fire(countdown.tip, "OnEnter")
    assert(tooltip.shown and tooltip.owner == countdown.tip and tooltip.text == "Show countdown"
        and tooltip.line:find("remaining time", 1, true), "the Countdown label does not explain itself")
    Fire(countdown.tip, "OnLeave")
    assert(not tooltip.shown, "leaving the label must hide its tooltip")
    -- A label that explains itself has no tooltip line; any other help is one short sentence.
    for _, field in ipairs(Page.FIELDS) do
        assert(field.help == nil or type(field.help) == "string" and field.help ~= "" and #field.help <= 100, "help of " .. field.key)
    end
    assert(pop.rows.threshold.hint.text == "All bars" and not pop.rows.readyAlpha.hint,
        "Warn below follows the module-wide setting, not the bar")
    do
        local warning, decimals = pop.rows.threshold, pop.rows.tenthsSeconds
        local config = Config()
        config.thresholdSeconds, config.thresholdColor, config.tenthsSeconds = 5.5, "00ffff", 2.5
        M.RequestRefresh()
        assert(warning.value.text == "5.5" and warning.swatch.fill.color[1] == 0 and warning.swatch.fill.color[2] == 1
            and warning.swatch.fill.color[3] == 1, "the warning threshold and swatch show the shared settings")
        assert(decimals.points[1][5] == warning.points[1][5] - 26 and decimals.value.text == "2.5"
            and decimals.hint.text == "All bars", "the decimal threshold is discoverable and shows its shared value")
        Fire(warning.value, "OnClick")
        warning.edit:SetText("3,5")
        Fire(warning.edit, "OnEnterPressed")
        assert(Page.SpellField("b2", "threshold") == 3.5 and warning.value.text == "3.5", "the warning field accepts decimal commas")
        Fire(decimals.plus, "OnClick")
        assert(Page.SpellField("b2", "tenthsSeconds") == 2.6, "the decimal threshold steps by tenths")
        Fire(decimals.value, "OnClick")
        decimals.edit:SetText("0")
        Fire(decimals.edit, "OnEnterPressed")
        assert(Page.SpellField("b2", "tenthsSeconds") == 0 and decimals.reset.shown, "zero explicitly disables inherited tenths")
        Fire(decimals.reset, "OnClick")
        assert(Page.SpellField("b2", "tenthsSeconds") == nil and decimals.value.text == "2.5", "reset resumes inherited tenths")

        local target, finish
        local openColors = W.OpenContextColors
        W.OpenContextColors = function(_, _, targets, onFinish)
            target, finish = targets[1], onFinish
            return true
        end
        writes = historyWrites
        Fire(warning.swatch, "OnClick")
        local r, g, b = target.get()
        assert(r == 0 and g == 1 and b == 1, "the picker opens on the shared warning color")
        local pickerOpen, watch = W.IsColorContextPickerOpen
        for _, frame in ipairs(frames) do if frame.events.GLOBAL_MOUSE_DOWN then watch = frame end end
        W.IsColorContextPickerOpen = function() return true end
        Fire(assert(watch), "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
        assert(pop:IsShown() and pop.key == "b2", "picker click dismissed the spell popover")
        W.IsColorContextPickerOpen = pickerOpen
        target.set(1, 0, 0)
        finish(true)
        assert(not Page.SpellField("b2", "thresholdColor") and historyWrites == writes, "cancel leaves the shared color inherited")
        Fire(warning.swatch, "OnClick")
        target.set(1, 0, 0)
        target.set(.2, .4, .6)
        assert(historyWrites == writes, "picker drag does not save intermediate colors")
        finish(false)
        assert(Page.SpellField("b2", "thresholdColor") == "336699" and historyWrites == writes + 1
            and warning.swatch.fill.color[1] == .2, "accept saves and paints one warning color override")
        W.OpenContextColors = openColors
        local function CopyWarning(color, threshold)
            local before = config.spellsData
            Click(grid:Tile("b2"), "RightButton")
            lastDropdown.onSelect("copy")
            Click(grid:Tile("b2"), "RightButton")
            lastDropdown.onSelect("bar")
            local fields = assert(Page.OwnSpellFields("b1"))
            assert(fields.thresholdColor == color and fields.threshold == threshold, "incomplete warning look")
            Page.RunUndo()
            assert(config.spellsData == before, "warning copy undo")
        end
        CopyWarning("336699", 3.5)
        Fire(warning.reset, "OnClick")
        assert(Page.SetSpellField("b2", "thresholdColor", "336699"))
        CopyWarning("336699", nil)
        Fire(pop.spec, "OnClick")
        assert(Page.SetSpellField("b2", "thresholdColor", ""))
        CopyWarning("", nil)
        Fire(warning.reset, "OnClick")
        Fire(pop.all, "OnClick")
        Fire(warning.reset, "OnClick")
        assert(not Page.SpellOverrides().e.b2 and warning.value.text == "5.5" and warning.swatch.fill.color[2] == 1,
            "the linked reset restores the shared warning threshold and color")
        config.thresholdSeconds, config.thresholdColor, config.tenthsSeconds = 0, "ff5a3c", 0
        M.RequestRefresh()
    end
    -- Say the name: On, or nothing (there is no bar setting to follow).
    local tts = pop.rows.tts
    assert(not tts.hint and tts.off.active and not tts.on.active, "Say the name starts off, without a bar hint")
    Fire(tts.on, "OnClick")
    assert(Page.SpellField("b2", "tts") == true and tts.on.active and tts.reset.shown, "Say the name: On failed")
    Fire(tts.on, "OnClick")
    assert(Page.SpellField("b2", "tts") == true, "a second On keeps it on")
    Fire(tts.off, "OnClick")
    assert(Page.SpellField("b2", "tts") == nil and tts.off.active and not tts.reset.shown, "Off must clear, not store false")
    assert(not pop.reset.enabled and pop.reset.points[1][2] == pop.close and not pop.more.shown,
        "an unchanged built-in spell has a disabled reset beside Close and no extra menu")
    assert(pop.move.chevron and pop.move.width == pop.remove.width and pop.remove.points[1][2] == pop.move)
    assert(pop.scope.text == "Edit for" and pop.all.active and not pop.spec.active and pop.spec.enabled)
    local spec = Page.Spec()
    assert(Page.SetSpellField("b2", "showGCD", true))
    Fire(pop.spec, "OnClick")
    assert(Page.spellSpecScope and Page.SpellField("b2", "showGCD") == true and not pop.rows.showGCD.reset.shown,
        "this-spec editing must show inherited shared values without pretending they are overrides")
    Fire(pop.rows.showGCD.off, "OnClick")
    assert(Page.SpellOverrides().e.b2.showGCD == true and Page.SpellOverrides().s[spec].b2.showGCD == false,
        "editing this spec must not overwrite the shared value")
    Fire(pop.rows.showGCD.reset, "OnClick")
    assert(Page.SpellField("b2", "showGCD") == true and Page.OwnSpellFields("b2") == nil,
        "resetting a spec choice must inherit shared again")
    Fire(pop.all, "OnClick")
    assert(not Page.spellSpecScope)
    assert(Page.SetSpellField("b2", "showGCD", nil))
end
-- Move to bar from the popover.
Fire(pop.move, "OnClick")
local names = {}
for _, item in ipairs(lastDropdown.values) do names[#names + 1] = item.value .. (item.disabled and "-" or "+") end
assert(table.concat(names, ",") == "uti+,def+,ext+,buf-,bar-", "move list must mark bars of the other family: " .. table.concat(names, ","))
lastDropdown.onSelect("ext")
assert(Keys("ext") == "b30,b2" and not pop.shown, "move to bar failed")
-- Stack options on a cooldown that shows its buff: steppers from Off, the
-- stack color beside its threshold, one history entry per gesture.
Click(grid.tiles[2], "LeftButton")
assert(pop.shown and pop.key == "b1" and pop.hasAura, "the popover did not open on the cooldown with a buff")
local stackGlow, stackColor = pop.rows.stackGlow, pop.rows.stackColorAt
assert(stackGlow and stackGlow.shown and stackColor.shown, "a cooldown that shows its buff offers the stack options")
assert(stackGlow.label.text == "Glow at stacks" and stackColor.label.text == "Color stacks from", "stack row labels")
assert(stackGlow.value.text == "Off" and stackColor.value.text == "Off" and not stackGlow.reset.shown
    and not stackColor.reset.shown and not stackGlow.hint and not stackColor.hint, "stack options start off, with no bar hint")
-- "Track on" (auraUnit) chooses where the entry's buff is looked for.
-- It precedes the stack icon rule. Automatic (0) stores nothing, Me, Target
-- and Both store the runtime's 2, 3 and 4.
local trackOn = pop.rows.auraUnit
assert(trackOn and trackOn.shown and trackOn.label.text == "Track on" and trackOn.choice.text == "Automatic"
    and not trackOn.reset.shown and trackOn.label.textColor[1] ~= 0.2, "a cooldown that shows its buff offers Track on, Automatic")
local replacement = pop.rows.replaceAura
assert(replacement and replacement.shown and replacement.label.text == "Replacement buff",
    "cooldown entries offer a replacement buff")
assert(replacement.points[1][5] < pop.rows.showAura.points[1][5]
    and trackOn.points[1][5] < replacement.points[1][5]
    and pop.rows.stackIcon.points[1][5] == trackOn.points[1][5] - 26 and stackGlow.parent == pop.pages.glow,
    "replacement selection sits before Track on and stack controls")
assert(Page.POP_X + trackOn.choice.width <= resetLeft, "the Track on choice runs under the reset button")
do
    local source=pop.rows.auraCountdown
    assert(source and source.shown and source.choice.text=="Buff or debuff","active aura time is the default")
    Fire(source.choice,"OnClick")
    lastDropdown.onSelect(2)
    assert(Page.SpellField("b1","auraCountdown")==2 and source.choice.text=="Cooldown" and source.reset.shown,
        "keep the cooldown number for just this spell")
    Fire(source.reset,"OnClick")
    assert(not Page.SpellField("b1","auraCountdown") and source.choice.text=="Buff or debuff")
end
do
    local nativeAura=pop.hasAura
    pop.hasAura=false
    Page.PaintPopover()
    assert(not trackOn.shown, "an unlinked cooldown offers no aura unit yet")
    assert(not pop.rows.auraCountdown.shown,"a spell without a linked aura has no competing timers")
    replacement.edit:SetText("Arcane Intellect")
    Fire(replacement.edit, "OnTextChanged", true)
    Fire(replacement.edit, "OnEnterPressed")
    pop.hasAura=false
    Page.PaintPopover()
    assert(Page.SpellField("b1", "replaceAura")==1459 and trackOn.shown,
        "chosen buff does not expose its tracking controls")
    assert(pop.rows.auraCountdown.shown,"replacement buffs offer the same countdown choice")
    Fire(replacement.reset,"OnClick")
    pop.hasAura=false
    Page.PaintPopover()
    assert(Page.SpellField("b1", "replaceAura")==nil and not trackOn.shown,
        "reset did not clear replacement tracking")
    pop.hasAura=nativeAura
    Page.PaintPopover()
end
-- The pandemic window per spell (owner request 2026-10-20): the last stack
-- row (buffs, and cooldowns that show their buff), On or Off against the
-- bar's switch; reset follows the bar again.
do
    local pan, index = pop.rows.pandemic, nil
    assert(pan and pan.shown and pan.label.text == "Pandemic window" and pan.on.active and not pan.off.active and not pan.reset.shown,
        "a cooldown that shows its buff offers the pandemic window, following the bar")
    for i, field in ipairs(Page.FIELDS) do if field.key == "pandemic" then index = i end end
    local field = Page.FIELDS[index]
    assert(Page.FIELDS[index - 1].key == "stackColorAt" and field.stack and field.bar == "pandemic" and field.kind == "bool",
        "the pandemic window is the last stack row and follows the bar's switch")
    writes = historyWrites
    Fire(pan.off, "OnClick")
    assert(Page.SpellField("b1", "pandemic") == false and historyWrites == writes + 1 and pan.reset.shown
        and CDM.Codec.DecodeSpells(Config().spellsData).e.b1.pandemic == false, "a spell's pandemic window off")
    Fire(pan.reset, "OnClick")
    assert(Page.SpellField("b1", "pandemic") == nil and not pan.reset.shown and pan.on.active and not pan.off.active,
        "the pandemic row follows the bar again")
end
do
    local field, index
    for i, candidate in ipairs(Page.FIELDS) do if candidate.key == "auraUnit" then field, index = candidate, i end end
    assert(field == trackOn.field and Page.FIELDS[index + 1].key == "stackIcon", "Track on must precede the stack icon rule")
    assert(field.kind == "choice" and field.stack and not field.cd and not field.aura and not field.auraLabel and not field.bar,
        "Track on is a stack row with one label and no bar value behind it")
    local choices = {}
    for i, item in ipairs(field.menu) do choices[i] = item.value .. "=" .. item.text end
    assert(table.concat(choices, ",") == "0=Automatic,2=Me,3=Target,4=Both,5=Group", "Track on choices: " .. table.concat(choices, ","))
    local valid = CDM.SPELL_FIELDS.auraUnit
    assert(not valid(0) and valid(1) and valid(2) and valid(3) and valid(4) and valid(5) and not valid(6) and not valid(2.5),
        "the catalog stores 1 to 5; Automatic from the popover stores nothing")
    -- The stored values mean what the runtime makes of them (EntryFill.lua).
    local file = assert(io.open(root .. "/MSUF_Suite_CooldownManager/EntryFill.lua", "rb"))
    local literal = file:read("*a"):match("AURA_UNIT%s*=%s*(%b{})")
    file:close()
    local units = assert(literal and loadstring("return " .. literal), "the runtime's Track on map is missing")()
    assert(units[1] == nil and units[2] == "player" and units[3] == "target" and units[4] == "both",
        "Me, Target and Both must be the runtime's player, target and both")
    -- Stack-row gating: Blizzard's buffs and cooldowns that show their buff,
    -- never a plain cooldown or an item. Custom auras can override their
    -- default unit, including the group recipient route for helpful buffs.
    local Applies = Page.FieldApplies
    assert(Applies(field, 2, "b", false) and Applies(field, 2, "a", false) and Applies(field, 2, "d", false)
        and Applies(field, 1, "b", true) and not Applies(field, 1, "b", false) and not Applies(field, 1, "s", false)
        and Applies(field, 1, "s", true) and not Applies(field, 1, "i", false) and not Applies(field, 1, "e", false),
        "Track on must follow the stack rows of Blizzard's entries")
    local stackField = Page.FIELDS[index + 1]
    assert(Applies(stackField, 2, "a", false) and Applies(stackField, 2, "d", false), "custom auras keep their stack rows")
    -- Picks: one history entry each through the codec the runtime reads.
    local tileB1 = grid:Tile("b1")
    assert(tileB1 and not tileB1.mark.shown, "b1 starts without spell options")
    writes = historyWrites
    Fire(trackOn.choice, "OnClick")
    assert(lastDropdown.owner == trackOn.choice and lastDropdown.values == field.menu and lastDropdown.current == 0,
        "the Track on list did not open on Automatic")
    lastDropdown.onSelect(3)
    assert(Page.SpellField("b1", "auraUnit") == 3 and historyWrites == writes + 1 and trackOn.choice.text == "Target"
        and trackOn.reset.shown and trackOn.label.textColor[1] == 0.2 and tileB1.mark.shown, "Track on: Target failed")
    assert(CDM.Codec.DecodeSpells(Config().spellsData).e.b1.auraUnit == 3, "the choice must reach the stored spell options")
    Fire(trackOn.choice, "OnClick")
    assert(lastDropdown.current == 3, "the Track on list must mark the current choice")
    lastDropdown.onSelect(4)
    assert(Page.SpellField("b1", "auraUnit") == 4 and trackOn.choice.text == "Both", "Track on: Both failed")
    lastDropdown.onSelect(2)
    assert(Page.SpellField("b1", "auraUnit") == 2 and trackOn.choice.text == "Me" and historyWrites == writes + 3,
        "Track on: Me failed")
    -- Automatic clears the field: the spell is no longer customised.
    writes = historyWrites
    lastDropdown.onSelect(0)
    assert(Page.SpellField("b1", "auraUnit") == nil and Page.SpellOverrides().e.b1 == nil and historyWrites == writes + 1
        and trackOn.choice.text == "Automatic" and not trackOn.reset.shown and trackOn.label.textColor[1] ~= 0.2
        and not tileB1.mark.shown, "Automatic must clear the field, not store 0")
    lastDropdown.onSelect(0)
    assert(historyWrites == writes + 1, "Automatic on an automatic spell must not write")
    -- The row's reset clears it back to Automatic.
    lastDropdown.onSelect(3)
    writes = historyWrites
    Fire(trackOn.reset, "OnClick")
    assert(Page.SpellField("b1", "auraUnit") == nil and historyWrites == writes + 1 and trackOn.choice.text == "Automatic"
        and not trackOn.reset.shown, "the Track on reset must clear it back to Automatic")
    -- An explicit 1 (automatic, from an import) reads Automatic too.
    assert(Page.SetSpellField("b1", "auraUnit", 1) and trackOn.choice.text == "Automatic", "a stored 1 must read Automatic")
    lastDropdown.onSelect(0)
    assert(Page.SpellField("b1", "auraUnit") == nil, "Automatic must clear a stored 1")
    -- Values outside the catalog are refused, Automatic's 0 among them.
    writes = historyWrites
    assert(not Page.SetSpellField("b1", "auraUnit", 0) and not Page.SetSpellField("b1", "auraUnit", 6)
        and not Page.SetSpellField("b1", "auraUnit", 2.5) and not Page.SetSpellField("b1", "auraUnit", "3")
        and Page.SpellField("b1", "auraUnit") == nil and historyWrites == writes, "Track on stored an invalid value")
    -- Without Menu2's list, the choice steps through Me, Target, Both and
    -- back to Automatic.
    local openList = W.OpenDropdown
    W.OpenDropdown = nil
    local stepped = {}
    for i = 1, 5 do
        Fire(trackOn.choice, "OnClick")
        stepped[i] = tostring((Page.SpellField("b1", "auraUnit"))) .. "=" .. trackOn.choice.text
    end
    W.OpenDropdown = openList
    assert(table.concat(stepped, ",") == "2=Me,3=Target,4=Both,5=Group,nil=Automatic",
        "Track on must step through its choices: " .. table.concat(stepped, ","))
    assert(Page.SpellOverrides().e.b1 == nil, "stepping back to Automatic must leave no spell options")
end
local stackReset = stackColor.reset.parent.width - stackColor.reset.width
assert(Page.POP_X + 22 + 2 + stackColor.value.width + 2 + 22 + 8 + stackColor.swatch.width <= stackReset,
    "the stack color swatch runs under the reset button")
local dr, dg, db = P.RGB("ff5a3c")
assert(stackColor.swatch.fill.color[1] == dr and stackColor.swatch.fill.color[2] == dg and stackColor.swatch.fill.color[3] == db
    and stackColor.swatch.alpha == 0.5, "the swatch shows the default stack color, dimmed while off")
writes = historyWrites
Fire(stackGlow.plus, "OnClick")
assert(Page.SpellField("b1", "stackGlow") == 1 and historyWrites == writes + 1 and stackGlow.value.text == "1"
    and stackGlow.reset.shown and stackGlow.label.textColor[1] == 0.2, "glow at stacks must step up from Off")
IsShiftKeyDown = function() return true end
Fire(stackGlow.plus, "OnClick")
IsShiftKeyDown = NoKey
assert(Page.SpellField("b1", "stackGlow") == 6, "Shift steps five stacks")
IsControlKeyDown = function() return true end
Fire(stackGlow.minus, "OnClick")
IsControlKeyDown = NoKey
assert(Page.SpellField("b1", "stackGlow") == nil and stackGlow.value.text == "Off" and not stackGlow.reset.shown,
    "stepping back to 0 must turn the stack glow off, not store 0")
assert(Page.SetSpellField("b1", "stackGlow", 99))
writes = historyWrites
Fire(stackGlow.plus, "OnClick")
assert(Page.SpellField("b1", "stackGlow") == 99 and historyWrites == writes, "glow at stacks stops at 99")
-- The stack comparison sits in the Glow at stacks row (owner 2026-10-29: the
-- separate row went unnoticed): a list with a chevron in front of the
-- threshold, its mark on the button, the rule in words on hover. The row's
-- reset clears both; a comparison alone marks the row as customised.
do
    local op = stackGlow.op
    assert(op and op.chevron and trackOn.choice.chevron and not pop.rows.stackGlowOp and op.text == ">=",
        "the comparison must be a list in the Glow at stacks row")
    assert(op.points[1][4] == Page.POP_X and stackGlow.minus.points[1][4] == Page.POP_X + op.width + 4
        and Page.POP_X + op.width + 4 + 22 + 2 + stackGlow.value.width + 2 + 22 <= resetLeft,
        "the comparison and its threshold must fit before the reset button")
    assert(Page.SetSpellField("b1", "stackGlow", 3))
    writes = historyWrites
    Fire(op, "OnClick")
    local field = op.field
    assert(lastDropdown.owner == op and lastDropdown.values == field.menu and lastDropdown.current == 0,
        "the comparison list did not open on At least")
    local words = {}
    for i, item in ipairs(field.menu) do words[i] = item.text .. " " .. item.mark end
    assert(table.concat(words, ",") == "At least >=,Exactly =,More than >,Fewer than <,At most <=",
        "comparison words: " .. table.concat(words, ","))
    lastDropdown.onSelect(4)
    assert(Page.SpellField("b1", "stackGlowOp") == 4 and historyWrites == writes + 1 and op.text == "<", "Fewer than failed")
    Fire(op, "OnEnter")
    assert(tooltip.owner == op and tooltip.text == "Stack comparison"
        and table.concat(tooltip.lines, " "):find("Glows below 3 stacks.", 1, true), "the comparison must say its rule")
    Fire(op, "OnLeave")
    Fire(stackGlow.tip, "OnEnter")
    assert(table.concat(tooltip.lines, " "):find("Glows below 3 stacks.", 1, true), "the row label must say the rule too")
    Fire(stackGlow.tip, "OnLeave")
    Fire(stackGlow.reset, "OnClick")
    assert(Page.SpellField("b1", "stackGlow") == nil and Page.SpellField("b1", "stackGlowOp") == nil and op.text == ">="
        and not stackGlow.reset.shown, "the row reset must clear the comparison too")
    assert(Page.SetSpellField("b1", "stackGlowOp", 3) and stackGlow.reset.shown and op.text == ">"
        and stackGlow.label.textColor[1] == 0.2, "a comparison alone marks the row as customised")
    Fire(op, "OnEnter")
    assert(table.concat(tooltip.lines, " "):find("The stack glow is off.", 1, true), "an unset threshold must say the glow is off")
    Fire(op, "OnLeave")
    Fire(stackGlow.reset, "OnClick")
    assert(Page.SpellField("b1", "stackGlowOp") == nil and Page.SetSpellField("b1", "stackGlow", 99))
end
for _ = 1, 3 do Fire(stackColor.plus, "OnClick") end
assert(Page.SpellField("b1", "stackColorAt") == 3 and stackColor.value.text == "3" and stackColor.swatch.alpha == 1,
    "color stacks from failed")
Fire(stackColor.swatch, "OnEnter")
assert(tooltip.shown and tooltip.owner == stackColor.swatch and tooltip.text == "Stack color", "the swatch explains itself")
Fire(stackColor.swatch, "OnLeave")
Fire(stackColor.swatch, "OnClick")
assert(lastDropdown.owner == stackColor.swatch and lastDropdown.values == Page.COLOR_MENU and lastDropdown.current == "",
    "the stack color list did not open")
local defaultItem = lastDropdown.values[1]
assert(defaultItem.value == "" and defaultItem.swatchColor[1] == dr and defaultItem.swatchColor[4] == 1
    and #lastDropdown.values == 9, "the color list starts with the default color")
writes = historyWrites
lastDropdown.onSelect("4db8ff")
local br, bg, bb = P.RGB("4db8ff")
assert(Page.SpellField("b1", "stackColor") == "4db8ff" and historyWrites == writes + 1
    and stackColor.swatch.fill.color[1] == br and stackColor.swatch.fill.color[3] == bb
    and stackColor.swatch.edge.color[1] == 0.2, "stack color pick failed")
Fire(stackColor.swatch, "OnClick")
assert(lastDropdown.current == "4db8ff", "the color list must mark the current color")
lastDropdown.onSelect("")
assert(Page.SpellField("b1", "stackColor") == nil, "picking the default color must clear the field")
-- Without Menu2's list, the swatch steps through the colors.
local openDropdown = W.OpenDropdown
W.OpenDropdown = nil
Fire(stackColor.swatch, "OnClick")
W.OpenDropdown = openDropdown
assert(Page.SpellField("b1", "stackColor") == "ffd200", "the swatch did not step to the next color")
-- A color alone customises the row; its reset clears both fields as one step.
Fire(stackColor.minus, "OnClick"); Fire(stackColor.minus, "OnClick"); Fire(stackColor.minus, "OnClick")
assert(Page.SpellField("b1", "stackColorAt") == nil and stackColor.reset.shown and stackColor.label.textColor[1] == 0.2,
    "a stack color without a threshold is still a choice")
Fire(stackColor.plus, "OnClick")
writes = historyWrites
Fire(stackColor.reset, "OnClick")
assert(Page.SpellField("b1", "stackColorAt") == nil and Page.SpellField("b1", "stackColor") == nil
    and historyWrites == writes + 1 and not stackColor.reset.shown, "the stack row reset must clear both fields at once")
-- The buff and its stacks show only with "Show active buff duration":
-- otherwise the stack rows (Track on among them) stay editable but dimmed.
assert(stackGlow.alpha == 1 and stackColor.alpha == 1 and trackOn.alpha == 1, "stack rows dimmed while the buff shows")
Fire(pop.rows.showAura.off, "OnClick")
assert(pop.rows.auraCountdown.alpha == 0.45,"the countdown choice must dim with the overlay off")
assert(stackGlow.alpha == 0.45 and stackColor.alpha == 0.45 and trackOn.alpha == 0.45 and pop.rows.glowStyle.alpha == 1,
    "stack rows must dim while the spell hides its buff")
Fire(stackGlow.tip, "OnEnter")
assert(tooltip.text == "Glow at stacks" and tooltip.line:find("Show active buff duration", 1, true),
    "a dimmed stack row must say why")
Fire(stackGlow.tip, "OnLeave")
Fire(trackOn.choice, "OnClick")
lastDropdown.onSelect(3)
assert(Page.SpellField("b1", "auraUnit") == 3 and trackOn.shown, "a dimmed Track on must stay editable")
Fire(pop.rows.showAura.reset, "OnClick")
assert(stackGlow.alpha == 1 and trackOn.alpha == 1, "stack rows must follow the spell's buff choice")
Config().ess_showAura = false
M.RequestRefresh()
assert(stackGlow.alpha == 0.45 and trackOn.alpha == 0.45, "stack rows must follow the bar's Show active buff duration")
Config().ess_showAura = true
M.RequestRefresh()
Fire(pop.reset, "OnClick")
assert(Page.SpellOverrides().e.b1 == nil and trackOn.choice.text == "Automatic" and not trackOn.reset.shown,
    "reset spell failed (Track on must go back to Automatic)")
Fire(pop.close, "OnClick")
-- Custom entries can be copied to the other specializations.
Click(grid.tiles[3], "LeftButton")
assert(pop.key == "i5512" and pop.actions[4] == pop.more and not pop.rows.procGlow.shown and pop.rows.readyGlow.shown,
    "item entries show item options and the copy action")
do
    local ready, full = Config().ess_readyGlow, Config().ess_fullChargeGlow
    Config().ess_readyGlow, Config().ess_fullChargeGlow = false, true
    Page.PaintPopover()
    assert(not pop.rows.readyResources.on.enabled, "items cannot use the full-charge glow")
    Config().ess_readyGlow, Config().ess_fullChargeGlow = ready, full
end
assert(pop.more.shown and pop.more.points[1][2] == pop.reset and pop.more.text == "")
Fire(pop.more, "OnClick")
assert(lastDropdown.values[1].text == "Copy to all specs" and lastDropdown.values[1].value == 4
    and pop.scroll.points[1][5] == -pop.top, "Copy belongs in More without shifting the editor")
assert(not pop.hasAura and not pop.rows.stackGlow.shown and not pop.rows.stackColorAt.shown and not pop.rows.auraUnit.shown,
    "items have no stack options and no Track on")
lastDropdown.onSelect(4)
assert(Lists().specs[63].ess[1] == "i5512" and Lists().specs[64].ess[1] == "i5512", "copy to specializations failed")
Fire(pop.close, "OnClick")
-- Aura entries get the buff options.
picker.set("buf")
M.RequestRefresh()
Click(grid.tiles[1], "LeftButton")
assert(pop.shown and pop.key == "b10" and pop.rows.auraGlow.shown and pop.rows.lossSound.shown and not pop.rows.readyGlow.shown,
    "buff entries must show buff options")
assert(pop.rows.sound.label.text == "Sound when gained", "buff sound label")
-- Glow style and color style buff glows too; stack options are always
-- live for buffs; a buff's own icon shows only while it is missing.
assert(pop.rows.glowStyle.shown and pop.rows.glowColor.shown, "buff entries must offer the glow style and color")
assert(pop.rows.stackGlow.shown and pop.rows.stackColorAt.shown and pop.rows.stackGlow.alpha == 1
    and pop.rows.stackColorAt.alpha == 1, "buff entries must offer the stack options at full strength")
local buffTrack = pop.rows.auraUnit
assert(buffTrack.shown and buffTrack.alpha == 1 and buffTrack.label.text == "Track on" and buffTrack.choice.text == "Automatic",
    "buff entries must offer Track on at full strength, under the same label")
assert(buffTrack.field.section.label == "Buff and stacks" and buffTrack.points[1][5] < pop.rows.showMissing.points[1][5] - 26
    and pop.rows.stackGlow.parent == pop.pages.glow and buffTrack.parent == pop.pages.display,
    "buff stack rows have their own section, Track on first")
Fire(buffTrack.choice, "OnClick")
lastDropdown.onSelect(4)
assert(Page.SpellField("b10", "auraUnit") == 4 and buffTrack.choice.text == "Both", "buff Track on failed")
Fire(pop.rows.glowStyle.choice, "OnClick")
lastDropdown.onSelect(3)
assert(Page.SpellField("b10", "glowStyle") == 3 and pop.rows.glowStyle.choice.text == "Pulse", "buff glow style failed")
Fire(pop.rows.stackGlow.plus, "OnClick")
Fire(pop.rows.stackColorAt.plus, "OnClick")
assert(Page.SpellField("b10", "stackGlow") == 1 and Page.SpellField("b10", "stackColorAt") == 1, "buff stack options failed")
Fire(pop.reset, "OnClick")
assert(Page.SpellOverrides().e.b10 == nil and buffTrack.choice.text == "Automatic", "reset buff options failed")
assert(pop.rows.icon.shown and pop.rows.icon.label.text == "Icon when missing (Enter)", "buff icon row must say when it applies")
-- Buffs name their text rows for what they show.
assert(pop.rows.timeText.shown and pop.rows.timeText.label.text == "Show countdown" and pop.rows.stackText.label.text == "Stacks"
    and pop.rows.textTop.label.text == "Text on top" and pop.rows.timeText.on.active,
    "buff text rows")
-- What Automatic picked, when the runtime says it.
runtime.units.b10 = "target"
Page.ui.grid.valid = false
M.RequestRefresh()
assert(pop.shown and buffTrack.choice.text == "Automatic: target", "Track on must say what Automatic picked")
runtime.units.b10 = nil
Page.ui.grid.valid = false
M.RequestRefresh()
assert(buffTrack.choice.text == "Automatic", "Track on without the runtime's answer")
-- Received buffs use their aura IDs even when Blizzard also knows the
-- spell. The suggestions and name/ID input both stay on the any-caster path.
local beforeReceived = Config().listsData
assert(Page.TogglePicker(grid.plus), "buff picker did not open")
local received = Page.picker
received.search:SetText("10060")
Fire(received.search, "OnTextChanged", true)
local receivedRows = VisibleRows()
assert(#receivedRows == 2 and receivedRows[2].key == "a10060", "Power Infusion suggestion missing")
for _, row in ipairs(received.rows) do
    if row.shown and row.item and row.item.key == "a10060" then Fire(row, "OnClick"); break end
end
assert(Keys("buf") == "b10,b11,a10060", "received Power Infusion was not added as a player buff")
received.search:SetText("innervate")
Fire(received.search, "OnTextChanged", true)
receivedRows = VisibleRows()
assert(#receivedRows == 2 and receivedRows[2].key == "a29166", "Innervate suggestion missing")
for _, row in ipairs(received.rows) do
    if row.shown and row.item and row.item.key == "a29166" then Fire(row, "OnClick"); break end
end
assert(Keys("buf") == "b10,b11,a10060,a29166", "received Innervate was not added")
received.idBox:SetText("1459")
Fire(received.idBox, "OnTextChanged", true)
assert(received.customBlizzard == nil and not received.echo.text:find("Blizzard's entry", 1, true),
    "received buff was redirected to Blizzard's caster entry")
Fire(received.addA, "OnClick")
assert(Keys("buf") == "b10,b11,a10060,a29166,a1459", "custom received buff did not keep its aura key")
Fire(received.close, "OnClick")
Config().listsData = beforeReceived
M.RequestRefresh()
-- Outgoing defensive picks use the client's classification and the learned
-- spellbook. The same ID remains separately available as a received buff.
do
    local previous, bank, classify = C_SpellBook, Enum.SpellBookSpellBank, C_Spell.IsExternalDefensive
    local ids = { 102342, 357170, 6940, 33206, 1459, 190456 }
    local names = { "Ironbark", "Time Dilation", "Blessing of Sacrifice", "Pain Suppression", nil, "Ignore Pain" }
    for i = 1, #ids do if names[i] then SPELLS[ids[i]] = { names[i], 1010 + i } end end
    Enum.SpellBookSpellBank = { Player = 1 }
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #ids } end,
        GetSpellBookItemInfo = function(i, book) assert(book == 1); return { spellID = ids[i] } end,
        IsSpellKnown = function(id) return id ~= 33206 end,
    }
    C_Spell.IsExternalDefensive = function(id) return id ~= 1459 and id ~= 190456 end
    assert(Page.TogglePicker(grid.plus))
    local rows = {}
    for i = 1, Page.picker.count do rows[Page.picker.items[i].key or false] = true end
    assert(rows.g102342 and rows.g357170 and rows.g6940 and rows.a102342 and rows.a190456)
    assert(not rows.g33206 and not rows.g1459, "unlearned or non-defensive spells must not appear as externals")
    Fire(Page.picker.close, "OnClick")
    C_SpellBook, Enum.SpellBookSpellBank, C_Spell.IsExternalDefensive = previous, bank, classify
    for i = 1, #ids do if names[i] then SPELLS[ids[i]] = nil end end
end
-- Potion suggestions use native player-aura keys, without needing an item
-- in the bags. Each gesture uses the existing list/history path.
do
    local beforePotions, customKind = Config().listsData, Config().c2_kind
    local function PotionQuery(query)
        pick.search:SetText(query)
        Fire(pick.search, "OnTextChanged", true)
        return VisibleRows()
    end
    local function PotionRow(key)
        for _, row in ipairs(pick.rows) do
            if row.shown and row.item and row.item.key == key then return row end
        end
    end
    local function PotionListener()
        for _, frame in ipairs(frames) do
            if frame.events.ITEM_DATA_LOAD_RESULT and frame.events.BAG_UPDATE_DELAYED then return frame end
        end
    end
    local function PotionEvent(event, ...)
        for _, frame in ipairs(frames) do
            if frame.events[event] then Fire(frame, "OnEvent", event, ...) end
        end
    end
    assert(not PotionListener(), "closed potion picker must not listen for bag or item updates")
    assert(Page.TogglePicker(grid.plus), "potion buff picker did not open")
    local listener = assert(PotionListener(), "visible aura picker must listen for bag and item-data updates")
    local scans = potionScans
    local potions = PotionQuery("potions")
    assert(#potions == 3 and potions[1].kind == "header" and potions[1].text == "Potions",
        "buff picker must offer the supported potions under a searchable Potions section")
    local potential = assert(PotionRow("a1236616"), "Light's Potential suggestion missing")
    local reckless = assert(PotionRow("a1236994"), "Potion of Recklessness suggestion missing")
    assert(potential.item.family == CDM.FAMILY.AURA and reckless.item.family == CDM.FAMILY.AURA,
        "potion suggestions must be player auras rather than item cooldowns")
    assert(potionScans == scans, "filtering potion suggestions must not scan bags")
    Fire(potential, "OnEnter")
    assert(table.concat(tooltip.lines, " "):find("instant healing and mana potions do not leave a buff.", 1, true),
        "potion tooltip must explain that the active buff is tracked")
    Fire(potential, "OnLeave")
    local beforeWrite, beforeEncode = historyWrites, encodes
    Fire(potential, "OnClick")
    assert(Keys("buf") == "b10,b11,a1236616" and historyWrites == beforeWrite + 1 and encodes == beforeEncode + 1,
        "one potion pick must persist its aura key through one history entry")
    Fire(potential, "OnClick")
    assert(Keys("buf") == "b10,b11,a1236616" and historyWrites == beforeWrite + 1,
        "picking the same potion twice must not duplicate it or write history")
    combat = true
    Fire(reckless, "OnClick")
    assert(Keys("buf") == "b10,b11,a1236616" and historyWrites == beforeWrite + 1,
        "potion picks must refuse combat without modifying the list")
    combat = false
    local oldCap, oldRow, oldKeep = Config().buf_maxIcons, Config().buf_perRow, Config().buf_keepSlots
    Config().buf_maxIcons, Config().buf_keepSlots = 3, true
    Fire(reckless, "OnClick")
    assert(Keys("buf") == "b10,b11,a1236616,a1236994", "the second potion must retain its own aura key")
    assert(reckless.status.text == "On this bar" and potential.status.text == "On this bar"
        and pick.note.text ~= Page.HiddenText("cap"), "a saved limit must not hide a selected potion")
    Fire(pick.close, "OnClick")
    potionItems[245902] = { name = "Fleeting Potion of Recklessness", spell = 1236994, cached = true }
    potionBags[0] = { 245902 }
    assert(Page.TogglePicker(grid.plus), "potion picker did not reopen")
    assert(#PotionQuery("fleeting") == 2, "the cauldron item must find the same saved potion row")
    local placed = assert(PotionRow("a1236994"))
    assert(placed.status.text == "On this bar", "reopening the picker lost a late aura")
    Fire(placed, "OnEnter")
    assert(not table.concat(tooltip.lines, " "):find(Page.HiddenText("cap"), 1, true), "obsolete limit in aura tooltip")
    Fire(placed, "OnLeave")
    local saved, prompts = Config().listsData, #questions
    Fire(placed, "OnClick")
    assert(#questions == prompts and Config().buf_maxIcons == 3 and Config().buf_perRow == oldRow and Config().listsData == saved,
        "an already selected aura must not prompt or rewrite layout or selection")
    potionItems[245902], potionBags[0] = nil, nil
    Config().buf_maxIcons, CATALOG.b11.known = 1, false
    Page.RebuildPicker()
    PotionQuery("ice barrier")
    local unknown = assert(PotionRow("b11"))
    assert(unknown.status.text ~= "Hidden" and not unknown.item.known, "unlearned buffs must remain distinct from capped cooldowns")
    Config().buf_maxIcons, Config().buf_keepSlots, CATALOG.b11.known = oldCap, oldKeep, true
    Page.RebuildPicker()
    assert(#PotionQuery("1236616") == 2 and PotionRow("a1236616").status.text == "On this bar",
        "reopened picker must find the saved potion by aura ID and retain its bar assignment")
    assert(#PotionQuery("recklessness") == 2 and PotionRow("a1236994").status.text == "On this bar",
        "potion suggestions must be searchable by the client spell name")
    for _, id in ipairs({ 1295132, 1236998, 1238443 }) do SPELLS[id] = { "Extra potion effect " .. id, 1016 } end
    Page.RebuildPicker()
    assert(#PotionQuery("potions") == 6, "all five available Retail potion presets must be offered")
    for _, id in ipairs({ 1295132, 1236998, 1238443 }) do
        assert(PotionRow("a" .. id), "available Retail potion preset missing: " .. id)
        SPELLS[id] = nil
    end
    local translate = M.Tr
    M.Tr = function(text)
        if text == "Potions" then return "Traenke" end
        return translate and translate(text) or text
    end
    Page.RebuildPicker()
    potions = PotionQuery("traenke")
    assert(#potions == 3 and potions[1].text == "Traenke",
        "the localized Potions section must find every potion, including names without potion")
    M.Tr = translate
    local potentialSpell, recklessSpell = SPELLS[1236616], SPELLS[1236994]
    SPELLS[1236616] = nil
    Page.RebuildPicker()
    potions = PotionQuery("potions")
    assert(#potions == 2 and potions[2].key == "a1236994", "unavailable potion spells must be skipped")
    SPELLS[1236994] = nil
    Page.RebuildPicker()
    assert(#PotionQuery("potions") == 0, "an unavailable potion list must not leave an empty section")
    SPELLS[1236616], SPELLS[1236994] = potentialSpell, recklessSpell
    local forever = Suite.Client.isForever
    Suite.Client.isForever = true
    Page.RebuildPicker()
    assert(#PotionQuery("potions") == 0, "Retail potion suggestions must not appear on Forever")
    assert(#PotionQuery("10060") == 2, "Forever must retain received-buff suggestions")
    Suite.Client.isForever = forever
    Fire(pick.close, "OnClick")
    assert(not listener.events.ITEM_DATA_LOAD_RESULT and not listener.events.BAG_UPDATE_DELAYED,
        "closing the aura picker must release item and bag listeners")
    scans = potionScans
    PotionEvent("BAG_UPDATE_DELAYED")
    PotionEvent("ITEM_DATA_LOAD_RESULT", 9011, true)
    assert(potionScans == scans, "closed picker must not scan bags on item or bag updates")
    for _, target in ipairs({ { "bar", 3 }, { "c2", 2 }, { "c2", 3 } }) do
        Config().c2_kind = target[2]
        picker.set(target[1])
        M.RequestRefresh()
        assert(Page.TogglePicker(grid.plus), "potion picker must open for every aura bar kind")
        assert(#PotionQuery("potions") == 3, "all aura bar kinds must offer potion suggestions")
        Fire(assert(PotionRow("a1236616")), "OnClick")
        assert(Page.WhereIs("a1236616") == target[1], "potion selection must save on the selected aura bar")
        Fire(pick.close, "OnClick")
    end
    picker.set("ess")
    M.RequestRefresh()
    scans = potionScans
    assert(Page.TogglePicker(grid.plus), "cooldown picker did not open after potion selections")
    PotionQuery("")
    assert(not PotionRow("a1236616") and not PotionRow("a1236994"),
        "cooldown bars must not offer potion buff suggestions")
    PotionEvent("BAG_UPDATE_DELAYED")
    assert(potionScans == scans and not PotionListener(), "cooldown picker must not scan or listen for potion inventory")
    Fire(pick.close, "OnClick")
    Config().listsData, Config().c2_kind = beforePotions, customKind
    picker.set("buf")
    M.RequestRefresh()

    -- Inventory suggestions use the client's item classification and use
    -- spell, including on Forever, with no hard-coded Forever spell IDs.
    SPELLS[700001], SPELLS[700002] = { "Bag potion effect", 1014 }, { "Loaded potion effect", 1015 }
    potionItems[9011] = { name = "Brilliant Draught Rank One", spell = 1236616, cached = true }
    potionItems[9012] = { name = "Brilliant Draught Rank Two", spell = 1236616, cached = true }
    potionItems[9021] = { name = "Inventory Draught", spell = 700001, cached = true }
    potionItems[9022] = { name = "Delayed Draught", spell = 700002, cached = false }
    potionItems[9023] = { name = "Food fixture", spell = 700002, cached = true, subclass = 5 }
    potionItems[9024] = { name = "Other item fixture", spell = 700002, cached = true, class = 7 }
    potionItems[9025] = { name = "Potion without a use spell", cached = true }
    potionBags[0], potionBags[4] = { 9011, 9012, 9023, 9024 }, { 9021, 9022, 9025 }
    assert(Page.TogglePicker(grid.plus), "inventory potion picker did not open")
    assert(#PotionQuery("potions") == 4, "static and inventory entries must deduplicate the same potion aura")
    for _, query in ipairs({ "9011", "9012", "rank one", "rank two" }) do
        assert(#PotionQuery(query) == 2 and PotionRow("a1236616"), "every item rank must find the deduplicated potion aura")
    end
    assert(#PotionQuery("9023") == 0 and #PotionQuery("9024") == 0,
        "non-potion item classes and consumable subclasses must not enter potion suggestions")
    assert(potionRequests[9022] == 1 and not potionRequests[9025],
        "only uncached potion data must be requested, once per picker opening")
    PotionEvent("BAG_UPDATE_DELAYED")
    PotionEvent("BAG_UPDATE_DELAYED")
    assert(potionRequests[9022] == 1, "repeated inventory updates must not repeat an outstanding item-data request")
    scans = potionScans
    combat = true
    PotionEvent("BAG_UPDATE_DELAYED")
    PotionEvent("ITEM_DATA_LOAD_RESULT", 9022, true)
    assert(potionScans == scans, "combat must refuse inventory rebuilds and delayed item completions")
    combat = false
    potionItems[9022].cached = true
    PotionEvent("ITEM_DATA_LOAD_RESULT", 9022, true)
    assert(#PotionQuery("9022") == 2 and PotionRow("a700002"), "item-data completion must refresh an open aura picker")
    assert(#PotionQuery("potions") == 5, "loaded inventory potion must join the existing static and bag choices")
    Suite.Client.isForever = true
    Page.RebuildPicker()
    assert(#PotionQuery("potions") == 4 and not PotionRow("a1236994"),
        "Forever must offer only its actual inventory potions, without Retail-only presets")
    assert(#PotionQuery("inventory draught") == 2, "Forever potion suggestions must be found by their item names")
    Fire(assert(PotionRow("a700001")), "OnClick")
    assert(Keys("buf") == "b10,b11,a700001", "Forever inventory potion must save its native player-aura key")
    scans = potionScans
    PotionQuery("700001")
    PotionQuery("9021")
    assert(potionScans == scans, "name and ID filtering must reuse inventory suggestions without rescanning")
    potionBags[4] = {}
    PotionEvent("BAG_UPDATE_DELAYED")
    assert(#PotionQuery("9021") == 0 and Keys("buf") == "b10,b11,a700001",
        "bag changes must refresh suggestions without deleting an already selected potion buff")
    Fire(pick.close, "OnClick")
    assert(not PotionListener(), "Forever picker close must release inventory listeners")
    scans = potionScans
    PotionEvent("BAG_UPDATE_DELAYED")
    PotionEvent("ITEM_DATA_LOAD_RESULT", 9022, true)
    assert(potionScans == scans, "closed Forever picker must not process inventory updates")
    Suite.Client.isForever = forever
    Config().listsData = beforePotions
    potionBags[0], potionBags[4] = nil, nil
    for id in pairs(potionItems) do potionItems[id] = nil end
    SPELLS[700001], SPELLS[700002] = nil, nil

    -- The cooldown picker uses real item keys and counts, and exposes both
    -- clients' presets without needing them in the current character's bags.
    local previousCatalog, previousCount, previousBook = S.CooldownManagerConsumableCatalog,
        C_Item.GetItemCount, C_SpellBook
    local stock = { [9011] = 3, [9013] = 6 }
    potionBags[0] = { 9011, 9013, 9011 }
    potionItems[9011] = { name = "Retail Tonic", cached = true }
    potionItems[9012] = { name = "Forever Tonic", cached = true }
    potionItems[9013] = { name = "Other Tonic", cached = true }
    SPELLS[7744], SPELLS[20600] = { "Will of the Forsaken", 1 }, { "Perception", 2 }
    local oldNativeRace = CATALOG.b30.spell
    CATALOG.b30.spell = 7744
    S.CooldownManagerConsumableCatalog = function() return {{9011}, {9012, 9011}}, {{7744}, {20600}} end
    C_Item.GetItemCount = function(id, bank, uses)
        assert(bank == false and uses == false, "picker must count individual bag items")
        return stock[id] or 0
    end
    C_SpellBook = { IsSpellKnownOrInSpellBook = function(id) return id == 7744 end }
    picker.set("ext")
    M.RequestRefresh()
    assert(Page.TogglePicker(grid.plus) and PotionListener(), "opened cooldown picker must watch bag stock")
    assert(pick.inBags.shown and not pick.inBags.enabled and pick.allItems.enabled)
    PotionQuery("tonic")
    assert(PotionRow("i9011").item.stock == 3 and PotionRow("i9013").item.stock == 6 and not PotionRow("i9012"))
    assert(#PotionQuery("20600") == 0 and #PotionQuery("will of the forsaken") == 2 and PotionRow("b30")
        and not PotionRow("s7744"), "known racials must reuse the existing native entry")
    Fire(pick.allItems, "OnClick")
    assert(pick.inBags.enabled and not pick.allItems.enabled)
    assert(#PotionQuery("tonic") == 4 and PotionRow("i9012").item.stock == 0,
        "the catalog must include out-of-stock choices without duplicating listed or bag entries")
    assert(#PotionQuery("perception") == 2 and PotionRow("s20600"))
    Fire(pick.inBags, "OnClick")
    assert(not PotionRow("s20600"))
    PotionQuery("tonic")
    stock[9011], potionBags[0] = nil, { 9013 }
    PotionEvent("BAG_UPDATE_DELAYED")
    assert(not PotionRow("i9011") and PotionRow("i9013").item.stock == 6)
    Fire(pick.close, "OnClick")
    assert(not PotionListener(), "closing the cooldown picker must release inventory listeners")
    S.CooldownManagerConsumableCatalog, C_Item.GetItemCount, C_SpellBook =
        previousCatalog, previousCount, previousBook
    CATALOG.b30.spell = oldNativeRace
    potionBags[0] = nil
    potionItems[9011], potionItems[9012], potionItems[9013], SPELLS[7744], SPELLS[20600] = nil, nil, nil, nil, nil
    M.RequestRefresh()
end
-- Buff Reminders' ID fields open this picker to choose one ID (UX12 SO-35): the usable
-- items in the bags or the known spells, or a typed ID; no bar, list or runtime logic.
do
    local chunk = assert(loadfile(root .. "/MSUF_Suite_Options/Pages/BuffReminders/BuffRemindersEditor.lua"))
    setfenv(chunk, strict)
    chunk("MSUF_Suite_Options", P)
    local previousBook, bank, blocked = C_SpellBook, Enum.SpellBookSpellBank, Page.EditorBlocked
    Enum.SpellBookSpellBank, SPELLS[700101] = { Player = 1 }, { "Test Shield", 1101 }
    C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 1 } end,
        GetSpellBookItemInfo = function() return { spellID = 700101 } end,
        IsSpellKnown = function() return true end,
    }
    potionBags[0] = { 9031, 9032 }
    potionItems[9031], potionItems[9032] = { name = "Test Flask", cached = true, spell = 70031 }, { name = "Rock", cached = true }
    Page.EditorBlocked = function() return "runtime not loaded" end
    local picked, note = {}, nil
    local body = Widget("Frame")
    local function Pick(id)
        picked[#picked + 1] = id
        return note
    end
    local function Row(key)
        for _, row in ipairs(pick.rows) do if row.shown and row.item and row.item.key == key then return row end end
    end
    local item = P.ReminderEditor.ChooseButton(ctx, Widget("EditBox", body), "item", nil, Pick)
    Fire(item, "OnClick")
    assert(pick.shown and pick.choose and pick.anchor == item and pick.title.text == "Choose an item"
        and not pick.addB.shown and not pick.hint.shown and not pick.inBags.shown,
        "Choose must open the picker for one item, without the Cooldown Manager runtime")
    assert(Row(9031) and not Row(9032), "only usable bag items are offered")
    Fire(Row(9031), "OnClick")
    assert(picked[1] == 9031 and not pick.shown, "a picked item must fill its field and close the picker")
    Fire(item, "OnClick")
    pick.idBox:SetText("9031")
    Fire(pick.idBox, "OnTextChanged", true)
    assert(pick.addA.enabled, "a typed item ID must be choosable")
    Fire(pick.addA, "OnClick")
    assert(picked[2] == 9031 and not pick.shown, "a typed item ID must fill its field")
    local spell = P.ReminderEditor.ChooseButton(ctx, Widget("EditBox", body), "spell", nil, Pick)
    note = "This reminder is already listed."
    Fire(spell, "OnClick")
    assert(pick.title.text == "Choose a spell" and Row(700101), "Choose must offer the known spells")
    Fire(Row(700101), "OnClick")
    assert(picked[3] == 700101 and pick.shown and pick.note.text == note, "a refused pick must stay open and say why")
    Fire(pick.close, "OnClick")
    Page.EditorBlocked = blocked
    assert(Page.TogglePicker(grid.plus) and not pick.choose and pick.addB.shown and pick.hint.shown,
        "the Cooldown Manager's own picker must come back whole")
    Fire(pick.close, "OnClick")
    C_SpellBook, Enum.SpellBookSpellBank, SPELLS[700101] = previousBook, bank, nil
    potionBags[0], potionItems[9031], potionItems[9032] = nil, nil, nil
    M.RequestRefresh()
end
picker.set("ess")
assert(not pop.shown, "changing the bar closes the popover")
M.RequestRefresh()

do
    local confirm, skinShape = P.Confirm, Suite.HostBridge.IconSkinShape
    local asked, accept, verb, cancel
    P.Confirm = function(key, text, callback, acceptLabel, cancelLabel)
        asked, accept, verb, cancel = text, callback, acceptLabel, cancelLabel
    end
    local border, masque = Control("showIconBorder"), Control("masque")
    local cdm = Config()
    local previous = { ess_iconShape = cdm.ess_iconShape, ess_showIconBorder = cdm.ess_showIconBorder,
        ess_masque = cdm.ess_masque, uti_showIconBorder = cdm.uti_showIconBorder }
    Suite.HostBridge.IconSkinShape = function() return "CIRCLE" end
    border.set(true)
    assert(cdm.ess_showIconBorder and cdm.ess_iconShape == 2 and not accept,
        "turning the border back on restores the skin's shape")
    cdm.uti_showIconBorder = true
    border.set(false)
    assert(cdm.ess_showIconBorder and accept and asked:find("Icon skins and Masque", 1, true)
        and verb == "Turn off" and cancel == "Cancel", "disabling borders must wait for an explicit confirmation")
    accept = nil -- Cancel/escape does not invoke the dialog's accept callback.
    assert(cdm.ess_showIconBorder)
    border.set(false)
    picker.set("uti")
    accept()
    assert(not cdm.ess_showIconBorder and cdm.uti_showIconBorder, "confirmation must stay bound to the original bar")
    picker.set("ess")
    cdm.ess_masque, accept = false, nil
    masque.set(true)
    assert(not cdm.ess_masque and not cdm.ess_showIconBorder and accept and asked:find("require", 1, true)
        and verb == "Turn on" and cancel == "Cancel", "Masque must check the border before applying")
    local getConfig = S.Config
    S.Config = function(id) return id == "cooldownManager" and {} or getConfig(id) end
    accept()
    S.Config = getConfig
    assert(not cdm.ess_masque and not cdm.ess_showIconBorder, "a confirmation must not apply to another profile")
    masque.set(true)
    combat = true
    accept()
    combat = false
    assert(not cdm.ess_masque and not cdm.ess_showIconBorder, "a confirmation must not apply in combat")
    masque.set(true)
    accept()
    assert(cdm.ess_masque and cdm.ess_showIconBorder, "accept applies Masque and the border together")
    P.SetMany("cooldownManager", previous)
    P.Confirm, Suite.HostBridge.IconSkinShape = confirm, skinShape
    M.RequestRefresh()
end

------------------------------------------------------------------ preview editor
-- The drawn icons are the spell editor: hover, click, middle-click, drag and
-- the + tile, on every bar type. The page lays pooled buttons over what the
-- runtime drew and never hooks the drawing itself.
do
    local SEPARATOR = " - "
    local HINT = "Click HUD or preview icons to edit; + adds spells."
    local TIP = "Left-click: settings" .. SEPARATOR .. "Drag: reorder" .. SEPARATOR .. "Middle-click: remove"
    local listsBefore = Config().listsData
    local hits, drag, canvas = ui.hits, ui.drag, runtime.frame
    local function Idle()
        if drag.host.scripts.OnUpdate then return false end
        for _, hit in ipairs(hits) do if hit.scripts.OnUpdate then return false end end
        return true
    end
    assert(Keys("ess") == "b3,b1,i5512", "unexpected start: " .. Keys("ess"))
    assert(ui.hitCount == 3 and hits[1].key == "b3" and hits[2].key == "b1" and hits[3].key == "i5512",
        "preview icons must carry the drawn entries")
    for i = 1, 3 do
        assert(hits[i].points[1][1] == "ALL" and hits[i].points[1][2] == canvas.icons[i], "preview button " .. i .. " is not on its icon")
    end
    assert(hits[1].dimmed and hits[1].dim.shown and not hits[2].dim.shown, "unlearned entries must be dimmed in the preview")
    assert(ui.plus.shown and ui.plus.points[1][2] == canvas and ui.plus.points[1][3] == "RIGHT",
        "the + tile must sit at the end of the drawing")
    -- The last note takes the hint's place until it clears itself.
    assert(Page.note and ui.previewLine.text == Page.note, "the preview line must show the last note")
    Page.ClearNote()
    assert(ui.previewLine.text == HINT and not ui.previewUndo.shown and ui.previewUndo._msuf2SkipHistoryCheckpoint
        and PendingTasks() == 0, "the hint line under the preview")
    for _, icon in ipairs(canvas.icons) do
        assert(next(icon.scripts) == nil and next(icon.hooks) == nil, "the page hooked the runtime's drawing")
    end
    -- At rest nothing runs per frame, and a repaint reuses every frame.
    assert(Idle(), "preview buttons run per frame at rest")
    local frameCount, hitPoints, plusPoints = #frames, hits[1].points, ui.plus.points
    M.RequestRefresh()
    M.RequestRefresh()
    assert(#frames == frameCount, "a preview repaint created frames")
    assert(hits[1].points == hitPoints and ui.plus.points == plusPoints, "a repaint of the same drawing re-anchored its buttons")
    -- Nor does it rescale the stage, resize the canvas or move the chips.
    local writesSeen = 0
    local function Count(self, value) writesSeen = writesSeen + 1; self.scale, self.height = value, value end
    ui.stage.SetScale, ui.canvas.SetHeight, ui.strip.SetHeight = Count, Count, Count
    local chipPoints = ui.chips.ess.points
    M.RequestRefresh()
    ui.stage.SetScale, ui.canvas.SetHeight, ui.strip.SetHeight = nil, nil, nil
    assert(writesSeen == 0 and ui.chips.ess.points == chipPoints, "a repaint of the same preview wrote layout")
    -- The preview buttons are pooled; a warm repaint shows and hides nothing.
    local shown, hidden = 0, 0
    for _, hit in ipairs(hits) do
        local show, hide = hit.Show, hit.Hide
        hit.Show = function(self, ...) shown = shown + 1; return show(self, ...) end
        hit.Hide = function(self, ...) hidden = hidden + 1; return hide(self, ...) end
    end
    M.RequestRefresh()
    for _, hit in ipairs(hits) do hit.Show, hit.Hide = nil, nil end
    assert(shown == 0 and hidden == 0, "a warm repaint showed or hid pooled preview buttons")
    assert(ui.host:List("hit") == hits, "the preview must use the kit pool")
    assert(ui.handle.scripts.OnKeyDown == nil and ui.previewBody.scripts.OnKeyDown == nil, "the bar handle took the keys")

    -- Hover: outline and a short tooltip, allocation-free.
    Fire(hits[2], "OnEnter")
    assert(hits[2].hover.shown and hits[2].lines[1].shown and tooltip.shown and tooltip.owner == hits[2]
        and tooltip.text == "Fireball"
        and tooltip.line == TIP .. "\n" .. "Right-click: copy or paste settings, duplicate, delete", "hover must outline the icon and name the spell")
    Fire(hits[2], "OnLeave")
    assert(not hits[2].hover.shown and not hits[2].lines[1].shown and not tooltip.shown, "leaving must clear the hover")
    Fire(hits[1], "OnEnter")
    assert(tooltip.text == "Arcane Blast" and tooltip.line == "Not learned right now.", "unlearned entries say so")
    Fire(hits[1], "OnLeave")
    local function Hover()
        Fire(hits[2], "OnEnter"); Fire(hits[2], "OnLeave")
        Fire(ui.plus, "OnEnter"); Fire(ui.plus, "OnLeave")
    end
    collectgarbage("collect")
    collectgarbage("stop")
    -- One pass first: a collection shrinks the Lua stack and the next call
    -- grows it again, which is not the hover's allocation.
    Hover()
    local before = collectgarbage("count")
    for _ = 1, 50 do Hover() end
    local grew = collectgarbage("count") - before
    collectgarbage("restart")
    assert(grew == 0, "hovering the preview allocated " .. grew .. " KB")

    -- Left or right click: the tile's popover, under the icon; again closes.
    local writes = historyWrites
    Click(hits[2], "LeftButton")
    assert(pop.shown and pop.key == "b1" and pop.anchor == hits[2] and pop.points[1][2] == hits[2]
        and pop.points[1][3] == "BOTTOMLEFT", "a click must open the spell's popover under its icon")
    assert(pop.hasAura and pop.rows.stackGlow.shown and pop.rows.auraUnit.shown and pop.rows.readyGlow.shown,
        "the preview opens the tile's popover rows")
    assert(hits[2].lines[1].shown and historyWrites == writes, "the open icon is outlined; opening writes nothing")
    Click(hits[2], "LeftButton")
    assert(not pop.shown and not hits[2].lines[1].shown, "clicking the icon again must close the popover")
    -- At small viewport heights the body must scroll before the popup
    -- starts covering a lower row in a multi-row preview.
    do
        local group, anchor = assert(ui.plus.frame), hits[2]
        local top, y1, y2, x1, x2 = UIParent.top, group.top, group.bottom, group.left, anchor.left
        UIParent.top, group.top, group.bottom, group.left, anchor.left = 800, 490, 360, 250, 288
        Click(anchor, "LeftButton")
        Fire(pop.tabs.display, "OnClick")
        assert(pop.liveCanvas == group and pop.points[1][3] == "BOTTOMLEFT" and pop:GetHeight() < 360)
        assert(pop.rows.timeText.parent == pop.pages.quick and pop.content:GetHeight() > pop:GetHeight() - pop.top)
        group.top, group.bottom = 260, 100
        Page.MovePopover(anchor)
        assert(pop.liveAbove and pop.points[1][3] == "TOPLEFT" and pop:GetHeight() > 360)
        Click(anchor, "LeftButton")
        UIParent.top, group.top, group.bottom, group.left, anchor.left = top, y1, y2, x1, x2
    end
    Click(hits[2], "RightButton")
    assert(lastDropdown.owner == hits[2] and lastDropdown.values[1].value == "copy", "a right click on a preview icon opens its menu")
    Click(hits[2], "LeftButton")
    assert(pop.shown and pop.anchor == hits[2], "a left click opens the popover")
    Fire(pop.rows.readyGlow.on, "OnClick")
    assert(Page.SpellField("b1", "readyGlow") == true and historyWrites == writes + 1 and pop.shown and pop.anchor == hits[2],
        "a popover edit is one history entry and keeps the popover on its icon")
    assert(grid:Tile("b1").edge.color[1] == 0.12, "the spell list must not light a tile for the preview's popover")
    -- The drawn icon marks the spell's own options, as its tile does, and
    -- its tooltip names them.
    assert(hits[2].mark.shown and not hits[1].mark.shown and not hits[2].ruleMark.shown, "the preview must mark own options")
    Fire(hits[2], "OnEnter")
    assert(tooltip.line == "Own options: Glow when ready", "the tooltip must name the spell's own options: " .. tostring(tooltip.line))
    Fire(hits[2], "OnLeave")
    Fire(pop.reset, "OnClick")
    assert(not hits[2].mark.shown, "the mark must go with the options")
    -- A choice only this specialization has marks the spell as well: the
    -- runtime reads shared choices with the specialization's on top.
    Page.spellSpecScope = true
    assert(Page.SetSpellField("b1", "readyGlow", true))
    Page.spellSpecScope = false
    assert(Page.SpellOverrides().e.b1 == nil and Page.SpellFields("b1", true).readyGlow == true, "a choice of this spec only")
    assert(hits[2].mark.shown and grid:Tile("b1").mark.shown, "a choice of this specialization only must mark the spell")
    Page.spellSpecScope = true
    assert(Page.ResetSpell("b1"))
    Page.spellSpecScope = false
    assert(not hits[2].mark.shown and not grid:Tile("b1").mark.shown, "the spec choice's mark goes with it")
    Click(hits[1], "LeftButton")
    assert(pop.shown and pop.key == "b3" and pop.anchor == hits[1] and hits[1].lines[1].shown and not hits[2].lines[1].shown,
        "an unlearned entry opens its popover, and only its icon is outlined")
    Fire(pop.close, "OnClick")
    assert(not pop.shown and not hits[1].lines[1].shown, "closing the popover clears the outline")
    -- An open popover follows its spell when the drawing changes under it.
    Click(hits[2], "LeftButton")
    assert(Page.RemoveEntry("ess", "b3"))
    assert(pop.shown and pop.key == "b1" and pop.anchor == hits[1] and pop.points[1][2] == hits[1]
        and hits[1].lines[1].shown and not hits[2].lines[1].shown, "the popover must follow its spell to its new icon")
    Config().listsData = listsBefore
    M.RequestRefresh()
    assert(pop.shown and pop.anchor == hits[2] and Keys("ess") == "b3,b1,i5512", "the popover must follow its spell back")
    Fire(pop.close, "OnClick")

    -- Middle-click removes, with the Undo line under the preview.
    writes = historyWrites
    Click(hits[2], "MiddleButton")
    assert(Keys("ess") == "b3,i5512" and historyWrites == writes + 1, "middle-click must remove the spell in one step")
    assert(Page.note == "Removed Fireball." and ui.previewLine.text == "Removed Fireball." and ui.previewUndo.shown
        and PendingTasks() == 1, "the preview must show the removal with its Undo")
    assert(ui.hitCount == 2 and hits[2].key == "i5512" and not hits[3].shown, "the preview must follow the removal")
    Click(ui.previewUndo, "LeftButton")
    assert(Keys("ess") == "b3,b1,i5512" and historyWrites == writes + 2 and PendingTasks() == 0 and not ui.previewUndo.shown
        and ui.previewLine.text == HINT, "Undo under the preview must bring the spell back")

    -- Whole-row Center retains left-to-right insertion on every tile.
    local previousVertical = Config().ess_vertical
    Config().ess_vertical = false
    M.RequestRefresh()
    hits[1].cx,hits[2].cx,hits[3].cx=80,120,160
    for i=1,3 do hits[i].cy=50 end
    cursorX,cursorY=80,50
    Fire(hits[1],"OnMouseDown","LeftButton")
    cursorX=165
    hits[3].mouseOver=true
    Fire(drag.host,"OnUpdate",0.01)
    assert(drag.dropAfter and drag.marker.points[1][3]=="RIGHT","Center third tile must insert after its right half")
    Page.CancelPreviewDrag(drag)
    hits[3].mouseOver=false
    -- Center-out cooldowns are drawn in list order: center, right, left.
    -- The outer half of each icon inserts after it; the inner half before.
    Config()[CDM.KEYS.ess.centerFirst]=true
    do
        local cfg, lists = Config(), Lists()
        local per, later, vertical, timer = cfg.ess_perRow, cfg.ess_laterPerRow, cfg.ess_vertical, cfg.ess_cooldownDuration
        lists.specs[62].ess = { "b3", "b1", "i5512", "s4", "s5", "s6", "s7", "s8", "s9" }
        cfg.listsData = assert(encodeLists(lists))
        cfg.ess_perRow, cfg.ess_laterPerRow, cfg.ess_vertical = 3, 2, false
        M.RequestRefresh()
        assert(ui.hitCount == 9 and hits[9].key == "s9")
        -- The last row starts at eight. Nine is right of center, unlike a uniform three-wide grid.
        hits[1].cx, hits[2].cx, hits[9].cx = 100, 140, 140
        hits[1].cy, hits[2].cy, hits[9].cy = 170, 170, 50
        cursorX, cursorY = 100, 170
        Fire(hits[1], "OnMouseDown", "LeftButton")
        hits[9].mouseOver = true
        cursorX, cursorY = 135, 50
        Fire(drag.host, "OnUpdate", 0.01)
        assert(drag.dropHit == hits[9] and not drag.dropAfter and drag.marker.points[1][3] == "LEFT", "mixed row inner half")
        cursorX = 145
        Fire(drag.host, "OnUpdate", 0.01)
        assert(drag.dropAfter and drag.marker.points[1][3] == "RIGHT", "mixed row outer half")
        writes = historyWrites
        Fire(hits[1], "OnMouseUp", "LeftButton")
        hits[9].mouseOver = false
        assert(Keys("ess") == "b1,i5512,s4,s5,s6,s7,s8,s9,b3" and historyWrites == writes + 1, "mixed row saved order")

        cfg.listsData, cfg.ess_cooldownDuration, cfg.ess_laterPerRow = listsBefore, true, 0
        M.RequestRefresh()
        hits[1].cx, hits[2].cx, hits[3].cx = 100, 100, 100
        hits[1].cy, hits[2].cy, hits[3].cy = 130, 90, 50
        cursorX, cursorY = 100, 130
        Fire(hits[1], "OnMouseDown", "LeftButton")
        hits[3].mouseOver, cursorY = true, 45
        Fire(drag.host, "OnUpdate", 0.01)
        assert(drag.dropAfter and drag.marker.points[1][3] == "BOTTOM", "timer rows ignore saved center-first")
        Page.CancelPreviewDrag(drag)
        hits[3].mouseOver = false
        -- Use real grid positions, including More rows wrapping a saved width of three after one icon.
        local engine = { Const = CDM }
        assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Grid.lua"))("Suite", { CDM = engine, NS = Suite })
        local grid, offsets, hud = engine.Grid, {}, assert(runtime.Surface("ess"))
        lists.specs[62].ess = { "b3", "b1" }
        local pair = assert(encodeLists(lists))
        cfg.ess_cooldownDuration = false
        local function CheckDrop(surface, view, n, dx, dy, after, label)
            local data = n == 2 and pair or listsBefore
            if cfg.listsData ~= data or canvas.count ~= n then
                cfg.listsData = data
                M.RequestRefresh()
            end
            canvas.layoutView = view
            Page.PaintPreviewIcons(surface, canvas, true, 62)
            assert(surface.hitCount == n, label)
            local buttons, state = surface.hits, surface.drag
            for i = 1, n do
                local w, h = grid.Footprint(view, i, 1)
                buttons[i].cx, buttons[i].cy = 100 + offsets[2*i-1] + w/2, 200 + offsets[2*i] - h/2
            end
            local first, target = buttons[1], buttons[n]
            if view.size == 16 and not view.vertical and view.align ~= CDM.ALIGN.CENTER then
                assert(math.abs(target.cx - first.cx) == 32 and math.abs(target.cy - first.cy) == 26, label .. " diagonal")
            end
            cursorX, cursorY = first.cx, first.cy
            Fire(first, "OnMouseDown", "LeftButton")
            target.mouseOver = true
            cursorX, cursorY = target.cx + dx, target.cy + dy
            Fire(state.host, "OnUpdate", 0.01)
            local edge = dx > 0 and "RIGHT" or dx < 0 and "LEFT" or dy > 0 and "TOP" or "BOTTOM"
            assert(state.dropHit == target and state.dropAfter == after and state.marker.points[1][3] == edge, label .. " " .. edge)
            local previous = historyWrites
            Fire(first, "OnMouseUp", "LeftButton")
            target.mouseOver = false
            local expected = n == 2 and (after and "b1,b3" or "b3,b1") or (after and "b1,i5512,b3" or "b1,b3,i5512")
            assert(Keys("ess") == expected and historyWrites == previous + (n == 2 and not after and 0 or 1), label .. " saved order")
        end
        local function CheckRows(n, laterCount, align, size, laterSize, height, spacing)
            for bits = 0, 7 do
                local column, up, center = bits >= 4, bits % 4 >= 2, bits % 2 == 1
                local view = { kind = CDM.KIND.COOLDOWN, perRow = 1, laterPerRow = laterCount, vertical = column,
                    grow = up and CDM.GROW.UP or CDM.GROW.DOWN, align = align, centerFirst = center,
                    size = size, laterSize = laterSize, height = height, spacing = spacing }
                grid.Offsets(view, n, offsets, 1)
                -- With equal sizes the last two centers share one coordinate. Unequal pairs advance across rows.
                local dx, dy = offsets[2*n-1] - offsets[2*n-3], offsets[2*n] - offsets[2*n-2]
                if laterSize > 0 then
                    if column then dy = 0 else dx = 0 end
                end
                assert((dx == 0) ~= (dy == 0))
                dx, dy = dx == 0 and 0 or dx > 0 and 5 or -5, dy == 0 and 0 or dy > 0 and 5 or -5
                for _, surface in ipairs({ ui, hud }) do
                    local label = table.concat({ surface.slot or "canvas", n, laterCount, align, size, laterSize, bits }, "/")
                    CheckDrop(surface, view, n, -dx, -dy, false, label)
                    CheckDrop(surface, view, n, dx, dy, true, label)
                end
            end
        end
        for n = 2, 3 do
            for width = 0, 2 do CheckRows(n, width, CDM.ALIGN.CENTER, 32, 0, 100, 4) end
        end
        for _, align in ipairs({ CDM.ALIGN.START, CDM.ALIGN.END, CDM.ALIGN.CENTER }) do
            CheckRows(2, 2, align, 16, 80, 50, 2)
            CheckRows(2, 2, align, 96, 32, 40, 4)
        end
        cfg.listsData = listsBefore
        cfg.ess_perRow, cfg.ess_laterPerRow, cfg.ess_vertical, cfg.ess_cooldownDuration = per, later, vertical, timer
        M.RequestRefresh()
        runtime.editor(true)
    end
    hits[1].cx, hits[2].cx, hits[3].cx = 100, 140, 60
    for i = 1, 3 do hits[i].cy = 50 end
    cursorX, cursorY = 100, 50
    Fire(hits[1], "OnMouseDown", "LeftButton")
    assert(drag.host.scripts.OnUpdate and not drag.active, "a press must arm the drag driver")
    cursorX = 101
    Fire(drag.host, "OnUpdate", 0.01)
    assert(not drag.active and not Page.ghost.shown, "the drag started below 3 px")
    cursorX = 65
    hits[3].mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.active and Page.ghost.shown and hits[1].dim.shown and drag.dropHit == hits[3] and not drag.dropAfter
        and drag.marker.shown and drag.marker.points[1][2] == hits[3] and drag.marker.points[1][3] == "RIGHT",
        "the inner half of a left-side icon must mark the place before it")
    cursorX = 45
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.dropAfter and drag.marker.points[1][3] == "LEFT",
        "the outer half of a left-side icon must mark the place after it")
    writes = historyWrites
    Fire(hits[1], "OnMouseUp", "LeftButton")
    Fire(hits[1], "OnClick", "LeftButton")
    hits[3].mouseOver = false
    assert(Keys("ess") == "b1,i5512,b3" and historyWrites == writes + 1, "preview reorder failed: " .. Keys("ess"))
    assert(Idle() and not Page.ghost.shown and not drag.marker.shown and not pop.shown,
        "the drop must end the drag without opening the popover")
    cursorX = 60
    Fire(hits[3], "OnMouseDown", "LeftButton")
    cursorX = 95
    hits[1].mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.dropHit == hits[1] and not drag.dropAfter and drag.marker.points[1][3] == "LEFT",
        "the left half must mark the place before")
    Fire(hits[3], "OnMouseUp", "LeftButton")
    hits[1].mouseOver = false
    assert(Keys("ess") == "b3,b1,i5512", "dropping before the first icon failed: " .. Keys("ess"))
    -- A short drag onto the source icon's inner half is a no-op.
    writes = historyWrites
    cursorX = 100
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 95
    hits[1].mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.dropHit == hits[1] and not drag.dropAfter, "the source icon marks before itself")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    hits[1].mouseOver = false
    assert(Keys("ess") == "b3,b1,i5512" and historyWrites == writes,
        "dropping before the source icon must not move it or write history")
    cursorX = 100
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 240
    ui.plus.mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.dropHit == ui.plus and drag.marker.points[1][2] == ui.plus and drag.marker.points[1][3] == "LEFT",
        "the + tile takes a drop at the end")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    ui.plus.mouseOver = false
    assert(Keys("ess") == "b1,i5512,b3", "dropping on + must move the spell to the end: " .. Keys("ess"))
    -- Onto a bar chip: moved there; a cooldown on a buff bar is refused.
    cursorX = 100
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 200
    ui.chips.uti.mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.dropSlot == "uti" and ui.chips.uti.drop.shown and not drag.marker.shown, "a bar chip must take the drop")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    ui.chips.uti.mouseOver = false
    assert(Keys("ess") == "i5512,b3" and Keys("uti"):find("b1", 1, true) and not ui.chips.uti.drop.shown
        and Page.note == "Moved Fireball to Utility cooldowns.", "dropping on a bar chip must move the spell there")
    cursorX = 100
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 200
    ui.chips.buf.mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    Fire(hits[1], "OnMouseUp", "LeftButton")
    ui.chips.buf.mouseOver = false
    assert(Page.noteError and Page.note == "That bar shows buffs." and ui.previewLine.textColor[1] == 1
        and Keys("ess") == "i5512,b3", "a cooldown dropped on a buff bar must be refused, in red")

    -- Combat: no hover, no click, no drag; combat mid-drag ends it.
    local keysNow = Keys("ess")
    tooltip.shown = false
    combat = true
    Fire(hits[1], "OnMouseDown", "LeftButton")
    assert(Idle(), "a preview drag armed in combat")
    Fire(hits[1], "OnEnter")
    assert(not hits[1].hover.shown and not tooltip.shown, "no hover in combat")
    Click(hits[1], "LeftButton")
    Click(hits[1], "MiddleButton")
    Click(ui.plus, "LeftButton")
    assert(not pop.shown and not Page.picker.shown and Keys("ess") == keysNow, "combat must refuse preview clicks")
    combat = false
    cursorX = 100
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 150
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.active and Page.ghost.shown, "preview drag did not start")
    combat = true
    Fire(drag.host, "OnUpdate", 0.01)
    combat = false
    assert(Idle() and not drag.active and not Page.ghost.shown, "combat must end a preview drag")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    assert(Keys("ess") == keysNow, "a drag ended by combat must not write")
    -- Hiding the preview (or the menu) ends a drag too.
    Fire(hits[1], "OnMouseDown", "LeftButton")
    Fire(drag.host, "OnHide")
    assert(Idle(), "hiding the preview left the drag driver running")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorX = 190
    Fire(drag.host, "OnUpdate", 0.01)
    ui.previewBody:Hide()
    assert(Idle() and not drag.active and not Page.ghost.shown and runtime.previewOn == false,
        "closing the page must end a preview drag")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    assert(Keys("ess") == keysNow, "a drag ended by closing the page must not write")
    ui.previewBody:Show()
    ctx.fixedPreview.record.onActivate()
    assert(Page.ui == ui and runtime.previewOn, "the page did not come back")

    -- An empty bar: dimmed samples and the + tile open the picker.
    picker.set("c1")
    M.RequestRefresh()
    assert(ui.hitCount == 3 and hits[1].key == false and hits[1].dimmed and hits[3].dim.shown,
        "an empty bar must show dimmed sample icons")
    Fire(hits[1], "OnEnter")
    assert(tooltip.text == "Sample icon", "samples say what they are")
    Fire(hits[1], "OnLeave")
    Fire(hits[1], "OnMouseDown", "LeftButton")
    assert(Idle(), "samples do not drag")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    Fire(hits[1], "OnClick", "LeftButton")
    local pick = Page.picker
    assert(pick.shown and pick.anchor == hits[1] and pick.title.text == "Add to Custom bar 1", "a sample must open the picker")
    Click(hits[1], "LeftButton")
    assert(not pick.shown, "clicking the sample again closes the picker")
    Click(ui.plus, "LeftButton")
    assert(pick.shown and pick.anchor == ui.plus, "the + tile must open the picker")
    Click(ui.plus, "LeftButton")
    assert(not pick.shown, "the + tile closes the picker again")

    -- A spell a bar rule hides in play carries the crossed eye, and its
    -- tooltip names the rule.
    picker.set("ext")
    M.RequestRefresh()
    assert(Keys("ext") == "b30,b2" and hits[2].key == "b2" and hits[2].ruleMark.shown and not hits[1].ruleMark.shown,
        "the preview must mark spells a bar rule hides")
    assert(hits[2].ruleMark.texture == grid.tiles[2].ruleMark.texture, "preview and spell tile need the same eye")
    Fire(hits[2], "OnEnter")
    assert(tooltip.line == "Hidden while ready (Hide icons that are ready).", "the hidden reason: " .. tostring(tooltip.line))
    Fire(hits[2], "OnLeave")
    -- An entry that Send excess cooldowns to moves shows on the other bar:
    -- no hidden eye, and its tile says where.
    runtime.moved.b30 = "uti"
    Config().ext_overflow = CDM.SLOT_INDEX.uti + 1
    M.RequestRefresh()
    local movedTile = grid:Tile("b30")
    Fire(movedTile, "OnEnter")
    assert(movedTile.movedTo == "uti" and not movedTile.ruleMark.shown
        and table.concat(tooltip.lines, " "):find(Page.MovedText("uti"), 1, true), "a moved entry must say where it shows")
    Fire(movedTile, "OnLeave")
    runtime.moved.b30 = nil
    Config().ext_overflow = 1
    M.RequestRefresh()
    assert(not grid:Tile("b30").movedTo, "the route gone, the tile follows")

    -- Buff bars (rows) and buff icons get the same buttons.
    picker.set("bar")
    M.RequestRefresh()
    assert(ui.kind == 3 and hits[1].key == "b20" and hits[1].points[1][2] == canvas.rows[1] and ui.hitCount == 1,
        "buff bar rows must get the same buttons")
    Click(hits[1], "LeftButton")
    assert(pop.shown and pop.key == "b20" and pop.anchor == hits[1] and pop.rows.auraGlow.shown,
        "a buff bar row opens its buff popover")
    Fire(pop.close, "OnClick")
    picker.set("buf")
    M.RequestRefresh()
    assert(ui.kind == 2 and hits[1].key == "b10" and hits[2].key == "b11" and hits[1].points[1][2] == canvas.icons[1],
        "buff icons must get the same buttons")
    -- Drawn downwards: the drag follows the drawing's own flow.
    hits[1].cx, hits[1].cy, hits[2].cx, hits[2].cy = 100, 60, 100, 30
    cursorX, cursorY = 100, 60
    Fire(hits[1], "OnMouseDown", "LeftButton")
    cursorY = 25
    hits[2].mouseOver = true
    Fire(drag.host, "OnUpdate", 0.01)
    assert(drag.axis == "y" and drag.sign == -1 and drag.dropAfter and drag.marker.points[1][3] == "BOTTOM",
        "a downward drawing must mark below the icon")
    Fire(hits[1], "OnMouseUp", "LeftButton")
    hits[2].mouseOver = false
    assert(Keys("buf") == "b11,b10", "buff reorder failed: " .. Keys("buf"))
    Click(hits[1], "MiddleButton")
    assert(Keys("buf") == "b10" and Page.note == "Removed Ice Barrier.", "middle-click must remove buffs too")

    Page.ClearNote()
    Config()[CDM.KEYS.ess.centerFirst]=nil
    Config().ess_vertical = previousVertical
    Config().listsData = listsBefore
    picker.set("ess")
    M.RequestRefresh()
    assert(Keys("ess") == "b3,b1,i5512" and Idle() and not ui.previewUndo.shown, "preview editor state not restored")
end

------------------------------------------------------------------ bars
Page.OpenAddBar(ui.addChip)
assert(lastDropdown.owner == ui.addChip, "add bar menu did not open")
lastDropdown.onSelect(2)
M.RequestRefresh()
assert(Config().c1_on and Config().c1_kind == 2 and Config().c1_name == "Buffs 1" and Page.selected == "c1", "adding a bar failed")
assert(ui.chips.c1.shown and ui.chips.c1.active, "the new bar has no chip")
assert(#lastDropdown.values == 3, "only new bar types are offered while no named bar is off")
Control("on").set(false)
assert(not Config().c1_on and Page.FreeCustom() == "c2", "new bars must prefer an unused custom slot")
Page.OpenAddBar(ui.addChip)
local offered = lastDropdown.values
assert(#offered == 5 and offered[4].header and offered[5].value == "c1" and offered[5].text == "Buffs 1"
    and offered[5].translate == false, "named bars that are off must be offered again")
lastDropdown.onSelect("c1")
assert(Config().c1_on and Config().c1_kind == 2 and Page.selected == "c1", "turning a bar back on failed")
M.RequestRefresh()
-- Once every slot was named, a new bar reuses one that is off: it starts
-- over (settings, name and spells) and does not land on the bar at 0, 0.
for i = 2, 6 do Config()["c" .. i .. "_name"] = "Old " .. i end
Config().c2_size, Config().c2_kind = 60, 3
local listsBeforeReuse = Config().listsData
local reused = Lists()
reused.specs[62] = reused.specs[62] or {}
reused.specs[62].c2 = { "s133" }
Config().listsData = CDM.Codec.EncodeLists(reused)
local listsReused = Config().listsData
assert(Config().c1_x == 0 and Config().c1_y == 0, "c1 must sit at the screen center for this check")
-- The list says which bar a new one starts over.
Page.OpenAddBar(ui.addChip)
local replacing = lastDropdown.values[1]
assert(replacing.value == 1 and replacing.text == "Cooldown bar (replaces Old 2)" and replacing.translate == false
    and replacing.tooltip:find("Old 2", 1, true) and lastDropdown.values[3].text == "Timer bar (replaces Old 2)",
    "reusing a slot must say which bar it starts over")
writes = historyWrites
assert(Page.AddBar(1) and Page.selected == "c2" and historyWrites == writes + 1, "reusing a bar slot failed")
assert(Config().c2_on and Config().c2_kind == 1 and Config().c2_name == "Cooldowns 2" and Config().c2_size == 36,
    "a reused bar kept its old settings")
assert(not (Lists().specs[62] and Lists().specs[62].c2), "a reused bar kept its old spells")
assert(Config().c2_x == 0 and Config().c2_y == -48, "a new bar landed on another bar")
assert(focused == PAGE .. "_cooldownManager_module", "a new bar must bring its name input into view")
-- Undo brings the old bar back, settings, name and spells, in one entry.
assert(Page.note == "Old 2 was reset for the new bar." and Page.undo, "reusing a slot must offer Undo")
Page.RunUndo()
assert(not Config().c2_on and Config().c2_name == "Old 2" and Config().c2_kind == 3 and Config().c2_size == 60
    and Config().c2_y == 0 and Config().listsData == listsReused and historyWrites == writes + 2,
    "Undo did not bring the reused bar back")
Config().listsData = listsBeforeReuse
Config().c2_size, Config().c2_kind = 36, 1
Config().c2_on = false
for i = 2, 6 do Config()["c" .. i .. "_name"] = "" end
Config().c2_y = 0
Page.ClearNote()

-- Bar actions, from a chip's right click or Basics: show or hide,
-- rename, move, reset, delete, and the settings of another bar.
M.RequestRefresh()
local function BarMenu(owner, button)
    lastDropdown = nil
    Fire(owner, "OnClick", button)
    return assert(lastDropdown and lastDropdown.owner == owner and lastDropdown, "bar actions did not open")
end
do
    local beforeCustomClick, customSelection = historyWrites, Page.selected
    local customMenu = BarMenu(ui.chips.c1, "LeftButton")
    assert(Page.selected == "c1" and Page.menuSlot == "c1" and Config().c1_on
        and historyWrites == beforeCustomClick and customMenu.values[4].value == "delete",
        "left-click must select the custom bar and expose Delete without changing its settings")
    Page.Select(customSelection)
end
local menu = BarMenu(ui.chips.c1, "RightButton")
local menuValues = {}
for i, item in ipairs(menu.values) do menuValues[i] = tostring(item.value) end
assert(Page.selected == "c2" and table.concat(menuValues, ",")
    == "hide,rename,reset,delete,copy,copy:ess,copy:uti,copy:def,copy:ext,copy:buf,copy:bar,copy:c2"
    and menu.values[1].text == "Hide this bar" and menu.values[3].text == "Reset this bar"
    and menu.values[5].header and menu.values[6].translate == false and menu.values[6].text == "Essential cooldowns"
    and not menu.values[3].disabled and menu.values[4].tooltip:find("undo", 1, true),
    "bar actions of a custom bar: " .. table.concat(menuValues, ","))
for _, item in ipairs(menu.values) do
    assert((item.destructive == true) == (item.value == "delete"), "only Delete should have the destructive style")
end
-- Copy: the look and behavior of another bar, never its name, type or place.
Config().buf_zoom, Config().buf_border, Config().buf_size = 20, 3, 30
local c1Anchor, c1Name = Config().c1_anchor, Config().c1_name
writes = historyWrites
menu.onSelect("copy:buf")
assert(questions[#questions] == "Replace the settings of Buffs 1 with those of Buffs? Name, type and position stay."
    and Asked("Replace"), "copying over a bar's settings must ask first")
assert(Config().c1_zoom == 20 and Config().c1_border == 3 and Config().c1_size == 30 and Config().c1_kind == 2
    and Config().c1_anchor == c1Anchor and Config().c1_name == c1Name and Config().c1_on and historyWrites == writes + 1,
    "copying bar settings failed")
assert(Page.note == "Buffs 1 now uses the settings of Buffs." and Page.undo, "the copy must offer Undo")
Page.RunUndo()
assert(Config().c1_zoom == CDM.INHERIT_ZOOM and Config().c1_border == 1 and Config().c1_size == 36 and historyWrites == writes + 2,
    "Undo did not take the copied settings back")
Config().buf_zoom, Config().buf_border = 8, 1
-- Reset, and an Undo refused once the bar changed since.
Config().c1_size = 50
BarMenu(ui.chips.c1, "RightButton").onSelect("reset")
assert(questions[#questions] == "Reset Buffs 1 to its defaults? Name, type and spells stay." and Asked("Reset"),
    "Reset this bar must ask first")
assert(Config().c1_size == 36 and Config().c1_name == c1Name and Config().c1_on and Page.undo, "reset this bar failed")
Config().c1_size = 44
Page.RunUndo()
assert(Config().c1_size == 44 and Page.noteError and Page.note:find("changed since", 1, true), "a stale Undo must be refused")
Config().c1_size = 36
-- Hide and show: a built-in bar that is off stays in the strip, dimmed.
BarMenu(ui.chips.uti, "RightButton").onSelect("hide")
M.RequestRefresh()
assert(not Config().uti_on and ui.chips.uti.shown and ui.chips.uti.alpha == 0.5, "a hidden built-in bar left the strip")
local utiPoints = ui.chips.buf.points
M.RequestRefresh()
assert(ui.chips.buf.points == utiPoints, "a repaint of the same strip moved its chips")
menu = BarMenu(ui.chips.uti, "RightButton")
assert(menu.values[1].value == "show" and menu.values[1].text == "Show this bar"
    and menu.values[2].value == "reset" and menu.values[3].value == "copy",
    "a hidden bar offers Show this bar; moving is Edit Mode's")
for _, item in ipairs(menu.values) do assert(item.value ~= "move", "the bar actions still offer a move") end
assert(menu.values[5] and not menu.values[5].destructive, "reopening on a built-in bar must clear the destructive style")
menu.onSelect("show")
assert(Config().uti_on, "showing a bar failed")
-- Rename selects the bar and brings its name input into view.
focused = nil
BarMenu(ui.chips.c1, "RightButton").onSelect("rename")
assert(Page.selected == "c1" and focused == PAGE .. "_cooldownManager_module", "rename did not open the bar's name")
-- Delete through the visible custom-bar dropdown: free the slot, move on, Undo.
local actionsButton = registered["menu2." .. PAGE .. ".cooldownManager.editor.actions"]
local reusedLists = Lists()
reusedLists.specs[62].c1 = { "s133" }
Config().listsData = CDM.Codec.EncodeLists(reusedLists)
local listsWithC1 = Config().listsData
writes = historyWrites
BarMenu(actionsButton)
assert(Page.menuSlot == "c1", "Basics actions must still target the selected bar")
BarMenu(ui.chips.c1, "LeftButton").onSelect("delete")
assert(questions[#questions] == "Delete Buffs 1 with its settings and its spells in every specialization?"
    and Asked("Delete"), "deleting a bar must ask first")
assert(not Config().c1_on and Config().c1_name == "" and Config().c1_kind == 1 and not Lists().specs[62].c1
    and Page.selected == "ess" and historyWrites == writes + 1 and Page.note == "Deleted Buffs 1.", "deleting a bar failed")
M.RequestRefresh()
assert(not ui.chips.c1.shown and Page.FreeCustom() == "c1", "a deleted bar must free its slot")
Page.RunUndo()
M.RequestRefresh()
assert(Config().c1_on and Config().c1_name == "Buffs 1" and Config().c1_kind == 2 and Config().listsData == listsWithC1
    and ui.chips.c1.shown, "Undo did not bring the deleted bar back")
Config().listsData = listsBeforeReuse
Page.ClearNote()
-- Reset page: every cooldown-manager setting and spell list in one history entry.
local configBefore = {}
for key, value in pairs(Config()) do configBefore[key] = value end
Config().listsData = listsWithC1
configBefore.listsData = listsWithC1
writes = historyWrites
local beforePageReset = historyProvider.capture()
assert(M.ResetPageToDefaults(PAGE), "cooldown-manager Reset page was unavailable")
assert(Config().listsData == "" and not Config().c1_on and historyWrites == writes + 1,
    "Reset page did not restore settings and spell lists as one history entry")
assert(historyProvider.restore(beforePageReset), "Reset page history could not restore the Suite state")
for key, value in pairs(configBefore) do
    assert(Config()[key] == value, "Undo of the module reset lost " .. key)
end
assert(historyWrites == writes + 1, "Reset page must write one history entry")
Config().listsData = listsBeforeReuse
Page.ClearNote()
-- The page's Reset runs the cooldown manager's own body: every setting, the
-- spell lists and the spell options back to the catalog defaults, one
-- history entry and an Undo line on the page that brings it all back.
do
    Config().listsData = listsWithC1
    Config().spellsData = assert(CDM.Codec.EncodeSpells({ e = { s133 = { showGCD = true } } }))
    Config().ess_size = 50
    S.ModuleState(ID).edited = { spellsData = true }
    local before = {}
    for key, value in pairs(Config()) do before[key] = value end
    writes = historyWrites
    assert(M.ResetPageToDefaults(PAGE) and historyWrites == writes + 1, "the page Reset was not one history entry")
    assert(Page.note == L["Cooldown Manager was reset: settings, spell lists and spell options."] and Page.undo,
        "the page Reset showed no Undo line")
    -- Catalog defaults, with the shared look on top as on every page Reset.
    local expected = {}
    for key, rule in pairs(P.catalog[ID].rules) do expected[key] = rule.default end
    expected.defaultsVersion = P.Suite.CDM.DEFAULTS_VERSION
    if expected.enabled then P.Suite.SuiteLooks.ApplyToConfig(ID, expected, P.Suite.DB.suite.globalLook) end
    for key in pairs(P.catalog[ID].rules) do
        assert(Config()[key] == expected[key], "the page Reset left " .. key .. " changed")
    end
    Page.RunUndo()
    assert(P.Edited(ID, "spellsData") and not P.Edited(ID, "ess_size"), "page Undo changed profile edit marks")
    for key in pairs(P.catalog[ID].rules) do
        assert(Config()[key] == before[key], "Undo of the page Reset lost " .. key)
    end
    Config().listsData = listsBeforeReuse
    Page.ClearNote()
end
Page.selected = "c1"
M.RequestRefresh()

-- Greyed controls say why; sections a bar does not use drop the bar's name
-- from their header; colors follow their own switch.
do
    local function Note(section)
        for _, child in ipairs(section.children or {}) do
            if child.kind == "FontString" and type(child.text) == "string"
                and (child.text:find("Turn on the Cooldown Manager switch", 1, true) or child.text:find("Not used by", 1, true)
                    or child.text:find("Greyed", 1, true) or child.text:find("own options", 1, true)) then
                return child.text
            end
        end
        return ""
    end
    local effects, text = ui.sections.effects, ui.sections.text
    Page.Select("bar")
    M.RequestRefresh()
    assert(effects._msuf2CollapsibleEntry.label.text == "Cooldown effects: Buff bars"
        and Note(effects) == "Greyed options are not used by this bar type.",
        "timer bars use the line-style controls beside the glow settings: " .. effects._msuf2CollapsibleEntry.label.text)
    assert(text._msuf2CollapsibleEntry.label.text == "Text: Buff bars", "the text switches apply to timer bars too")
    Config().enabled = false
    M.RequestRefresh()
    assert(Note(ctx.sections[2]) == "Turn on the Cooldown Manager switch at the top to edit these.",
        "module off: " .. Note(ctx.sections[2]))
    Config().enabled = true
    Page.Select("ess")
    M.RequestRefresh()
    assert(Note(effects) == "" and effects._msuf2CollapsibleEntry.label.text == "Cooldown effects: Essential cooldowns",
        "a used section names its bar")
    local glow
    for _, target in ipairs(effects.colorShortcut.options.getTargets()) do
        if target.sourceSettingKey == "msufsuite.cooldownManager.c1_glowColor" then glow = target end
    end
    Config().ess_glowTint = false
    assert(glow and not glow.isEnabled(), "Glow color must follow Tint glows")
    Config().ess_glowTint = true
    assert(glow.isEnabled(), "Glow color with Tint glows on")
    Config().ess_glowTint = false
    -- Custom timer bars keep the countdown switch the runtime reads for them.
    Config().c3_kind = 3
    assert(Page.Relevant("c3", "cdText") and Page.Relevant("c3", "stackText") and Page.Relevant("c3", "textTop")
        and Page.Relevant("c3", "cdSize"), "custom timer bars use the text switches")
    Config().c3_kind = 1
    -- A named custom bar that is off stays in the strip; an unused slot does not.
    Config().c3_name = "Spare"
    M.RequestRefresh()
    assert(ui.chips.c3.shown and ui.chips.c3.alpha == 0.5 and not ui.chips.c4.shown, "set-up bars stay listed, dimmed")
    Config().c3_name = ""
    M.RequestRefresh()
end
Page.selected = "c1"
M.RequestRefresh()
-- Attached to a bar that is off: the summary says so, and the shortcut retains the selection.
Config().ess_on = false
assert(Page.Summary("uti"):find("anchor off; takes the place of Essential cooldowns", 1, true),
    "summary hides that the parent bar is off: " .. Page.Summary("uti"))
assert(Page.Summary("buf"):find("Utility cooldowns", 1, true) and not Page.Summary("buf"):find("(off)", 1, true),
    "a bar on a shown parent is attached as usual")
-- Moving a bar is the host toolbar's Edit Mode (UX12 D2): no page button opens a mover.
Page.selected = "ess"
M.RequestRefresh()
assert(registered["menu2." .. PAGE .. ".cooldownManager.action.move"] == nil and Page.MoveTarget == nil,
    "the page still has its own Edit Mode button")
Config().ess_on = true
Page.selected = "c1"
M.RequestRefresh()
Fire(ui.chips.ess, "OnClick")
assert(Page.selected == "ess", "chip click did not select its bar")
M.RequestRefresh()
assert(Page.OpenBlizzardSettings() and toggledBlizzard == 1 and not M.frame.shown, "Blizzard's Cooldown Settings did not open")
M.frame:Show()
-- The dock opens Basics on click. Position edits belong to the Edit Mode mover.
local handle = ui.handle
assert(handle.shown, "preview handle missing")
focused = nil
do
    local x, y = Config().ess_x, Config().ess_y
    local point = runtime.frame.points[1]
    Fire(handle, "OnMouseDown", "LeftButton")
    assert(not focused and not handle.scripts.OnUpdate and point[1] == "CENTER" and point[4] < 0)
    Fire(handle, "OnClick", "LeftButton")
    assert(focused == PAGE .. "_basics" and Config().ess_x == x and Config().ess_y == y,
        "the preview rim must open Basics without writing coordinates")
end
do
    local open = _G.MSUF2_Open
    local scope = Page.spellSpecScope
    _G.MSUF2_Open = function(key) return key == PAGE end
    local loaded = Suite.Client.IsAddOnLoaded
    Suite.Client.IsAddOnLoaded = function() return false end
    assert(Page.SelectSpec(266))
    for _, slot in ipairs({ "ess", "uti", "buf", "c1" }) do
        focused = nil
        assert(Suite.Menu.OpenCooldownBar(slot) and Page.selected == slot and focused == PAGE .. "_basics" and not Page.ForeignSpec(),
            "Edit Mode deep link must select and focus " .. slot)
        assert(ui.sections.basics._msuf2CollapsibleEntry.label.text == "Basics: " .. Page.BarName(slot))
    end
    assert(not Suite.Menu.OpenCooldownBar("missing") and Page.selected == "c1", "an invalid route selected another bar")
    _G.MSUF2_Open, Suite.Client.IsAddOnLoaded = open, loaded
    Page.spellSpecScope = scope
    assert(Page.Select("ess"))
end

------------------------------------------------------------------ simulation and preview mode
-- Simulate is offered only while the module runs; the toggle shows what the
-- runtime actually plays.
local simulate = registered["menu2." .. PAGE .. ".cooldownManager.preview.simulate"]
-- The native expander grows from 88px to 130px for "Compact Preview".
-- Resolve actual anchors, so a fixed Simulate offset cannot hide the overlap.
do
    local toolbar = ctx.fixedPreview.toolbar
    local expander = ctx.fixedPreview.section.expander
    local function Span(frame, width)
        if frame == toolbar then return 0, width end
        local left, right
        for _, point in ipairs(frame.points) do
            local a, b = Span(point[2], width)
            local relative = point[3] == "LEFT" and a or b
            if point[1] == "LEFT" then left = relative + point[4] end
            if point[1] == "RIGHT" then right = relative + point[4] end
        end
        return left or right - frame:GetWidth(), right or left + frame:GetWidth()
    end
    local expanded = expander.expanded
    for _, width in ipairs({400, 900}) do
        for _, mode in ipairs({"Open", "Close"}) do
            expander[mode](expander)
            local simulateLeft, simulateRight = Span(simulate, width)
            local expandLeft, expandRight = Span(expander.button, width)
            assert(simulateLeft >= 0 and expandRight <= width and simulateRight + 6 <= expandLeft,
                "preview toolbar buttons overlap in " .. mode .. " at width " .. width)
        end
    end
    -- Relative anchors also follow a wider label/font without a new layout.
    expander.button:SetWidth(180)
    local _, simulateRight = Span(simulate, 900)
    local expandLeft = Span(expander.button, 900)
    assert(simulateRight + 6 <= expandLeft, "a wider preview button collided with Simulate")
    if expanded then expander:Open() else expander:Close() end
end
S.states[ID].active = false
M.RequestRefresh()
assert(not simulate.enabled, "Simulate must be off while the module does not run")
S.states[ID].active = true
M.RequestRefresh()
assert(simulate.enabled, "Simulate must be available while the module runs")
runtime.refuse = true
assert(not Page.SetSimulate(true) and not Page.simulating and not simulate.active, "a refused simulation shows as running")
runtime.refuse = nil
Fire(ctx.fixedPreview.toolbar, "OnShow")
assert(Page.SetSimulate(true) and runtime.simulate == true and simulate.active, "simulate did not start")
runtime.reflowCanvas = true
assert(Page.Select("buf"))
assert(ui.hitCount == 0 and not ui.plus.shown and not ui.hits[1].shown and ui.hits[1].key == nil,
    "a moving aura preview has no stale button over an icon or vacant slot")
assert(not Page.SetSimulate(false) and ui.hitCount > 0 and ui.plus.shown and ui.hits[1].shown,
    "stopping the motion restores icon editing")
runtime.reflowCanvas = nil
assert(Page.Select("ess") and Page.SetSimulate(true))
runtime.refuse = true
M.RequestRefresh()
assert(not Page.simulating and not simulate.active, "the toggle must follow a simulation the runtime ended")
runtime.refuse = nil
assert(Page.SetSimulate(true), "simulate did not restart")
-- The module switched on while the page is open gets the preview mode.
runtime.inactive = true
S.CooldownManagerSetPreview(false)
M.RequestRefresh()
assert(runtime.previewOn == false, "an inactive runtime refused the preview mode")
runtime.inactive = nil
M.RequestRefresh()
assert(runtime.previewOn == true, "the preview mode did not start when the module came on")

------------------------------------------------------------------ layouts
-- Menu2 builds one layout per window size and reuses them without a new
-- build. A layout built while another is shown does not take the page over;
-- the one being shown does, and a cached one hiding late stops nothing.
local ctx2 = { key = PAGE, width = 900, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
spec.build(ctx2)
assert(Page.ui == ui and ui.live, "a layout built in the background took the page over")
local released = runtime.released
ctx2.fixedPreview.record.onActivate()
local ui2 = Page.ui
assert(ui2 ~= ui and ui2.live and runtime.previewOn and runtime.simulate, "the shown layout did not take the page over")
ui.previewBody:Hide()
assert(runtime.previewOn == true and runtime.simulate == true and runtime.released == released + 1 and Page.ui == ui2,
    "a cached layout hiding late stopped the preview of the shown one")
ui2.chips.uti.mouseOver = true
assert(Page.ChipUnderCursor() == "uti", "drops must target the chips of the shown layout")
ui2.chips.uti.mouseOver = false
ui.previewBody:Show()
ctx.fixedPreview.record.onActivate()
ui2.previewBody:Hide()
assert(Page.ui == ui and ui.live and not ui2.live and runtime.previewOn == true, "switching back did not rebind the page")

------------------------------------------------------------------ combat refusal
local text = Config().listsData
writes = historyWrites
Click(grid.tiles[1], "LeftButton")
assert(pop.shown, "popover should be open before combat")
local watcher
for _, frame in ipairs(frames) do if frame.events.PLAYER_REGEN_DISABLED then watcher = frame end end
assert(watcher and watcher.events.GLOBAL_MOUSE_DOWN, "popups do not listen for combat and outside clicks")
do
    local pickerOpen = W.IsColorContextPickerOpen
    W.IsColorContextPickerOpen = nil
    Fire(watcher, "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(not pop.shown and not watcher.events.GLOBAL_MOUSE_DOWN, "outside click on a host without picker state")
    Click(grid.tiles[1], "LeftButton")
    W.IsColorContextPickerOpen = function() return false end
    Fire(watcher, "OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(not pop.shown and not watcher.events.GLOBAL_MOUSE_DOWN, "a closed picker must not retain the spell popover")
    W.IsColorContextPickerOpen = pickerOpen
    Click(grid.tiles[1], "LeftButton")
    assert(pop.shown and watcher.events.PLAYER_REGEN_DISABLED, "reopened popover must still close on combat")
end
combat = true
focused = nil
-- Even an invalidated editor must leave the spell list and its visibility marks alone in combat.
do
    local paint, valid, source = grid.PaintTiles, grid.valid, S.CooldownManagerBarEntries
    local function Unexpected() error("combat refresh queried the spell list or painted visibility marks") end
    grid.valid, grid.PaintTiles, S.CooldownManagerBarEntries = false, Unexpected, Unexpected
    M.RequestRefresh()
    ui.PaintPreview()
    grid.valid, grid.PaintTiles, S.CooldownManagerBarEntries = valid, paint, source
end
Click(handle, "LeftButton")
assert(focused == nil and handle.scripts.OnUpdate == nil, "preview handle accepted combat input")
do
    local pickerOpen = W.IsColorContextPickerOpen
    W.IsColorContextPickerOpen = function() return true end
    Fire(watcher, "OnEvent", "PLAYER_REGEN_DISABLED")
    W.IsColorContextPickerOpen = pickerOpen
end
assert(not pop.shown and not watcher.events.PLAYER_REGEN_DISABLED, "combat did not close the popups")
assert(not Page.AddEntry("ess", "b5", 1) and not Page.RemoveEntry("ess", "b1") and not Page.MoveEntry("b1", "uti"),
    "list edits must be refused in combat")
assert(not Page.SetSpellField("b1", "readyGlow", true) and not Page.TogglePicker(grid.plus) and not Page.AddBar(1),
    "combat must refuse spell options, the picker and new bars")
assert(not Page.SetSpellField("b1", "stackGlow", 3) and not Page.ClearSpellFields("b1", { "stackColorAt", "stackColor" })
    and not Page.SetSpellField("b1", "auraUnit", 3)
    and not Page.OpenSoundPicker(handle, "", function() end) and not sounds.shown,
    "combat must refuse stack options and the sound picker")
Click(grid.tiles[1], "MiddleButton")
Fire(grid.tiles[1], "OnMouseDown", "LeftButton")
assert(host.scripts.OnUpdate == nil, "drag armed in combat")
lastDropdown = nil
do
    local selectedInCombat = Page.selected
    Fire(ui.chips.c1, "OnClick", "LeftButton")
    assert(Page.selected == selectedInCombat and lastDropdown == nil, "custom bar click opened actions in combat")
end
Fire(ui.chips.ess, "OnClick", "RightButton")
assert(lastDropdown == nil and not Page.OpenBarMenu(ui.chips.ess, "ess") and not Page.OpenAddBar(ui.addChip)
    and not Page.CopyBarSettings("uti", "ess") and not Page.ResetBar("ess") and not Page.DeleteBar("c1")
    and not Page.ResetModule() and not M.ResetPageToDefaults(PAGE) and not Page.CopyListToSpecs("ess")
    and not Page.FocusName(),
    "combat must refuse bar actions, resets and copies")
size.set(30)
assert(Config().listsData == text and historyWrites == writes and Config().ess_size ~= 30, "combat wrote settings")
combat = false

------------------------------------------------------------------ teardown
Click(grid.tiles[1], "MiddleButton")
assert(PendingTasks() == 1, "undo line timer missing")
Click(grid.tiles[1], "LeftButton")
Fire(grid.tiles[1], "OnMouseDown", "LeftButton")
ui.previewBody:Hide()
host:Hide()
assert(PendingTasks() == 0 and host.scripts.OnUpdate == nil, "hiding the page left a timer or drag driver")
assert(not pop.shown and not watcher.events.PLAYER_REGEN_DISABLED and not watcher.events.GLOBAL_MOUSE_DOWN, "popups outlived the page")
assert(runtime.previewOn == false and runtime.simulate == false and runtime.released > 0, "preview mode outlived the page")

------------------------------------------------------------------ live HUD editor
do
    local buff = assert(runtime.Surface("buf"))
    assert(not buff.hits[1]:IsVisible() and not buff.plus:IsVisible(), "the HUD editor outlived the menu")
    local buffOn, emptyOn = Config().buf_on, Config().c6_on
    local slot, target, scope = Page.selected, Page.targetSpec, Page.spellSpecScope
    Config().buf_on, Page.targetSpec = true, nil
    ui.previewBody:Show()
    ctx.fixedPreview.record.onActivate()
    assert(runtime.Surface("buf") == buff and buff.hits[1]:IsVisible(), "cached activation must reuse hit frames")

    -- A low bar on a 768 high screen, its spell 30 right of the bar's edge.
    UIParent.top, buff.canvas.left, buff.canvas.top, buff.canvas.bottom, buff.hits[1].left = 768, 500, 160, 120, 530
    Click(buff.hits[1], "LeftButton")
    assert(Page.selected == "buf" and Page.popover:IsShown() and Page.popover.anchor == buff.hits[1]
        and Page.popover.key == "b10", "a HUD click must select the right bar and open the exact spell")
    -- The popover opens beside its live bar, on the side with more room, so
    -- the bar it edits stays in sight; it follows the bar and writes nothing
    -- while the bar keeps its place.
    local point = Page.popover.points
    assert(#point == 1 and point[1][1] == "BOTTOMLEFT" and point[1][2] == buff.canvas and point[1][3] == "TOPLEFT"
        and point[1][4] == 30 and point[1][5] > 0, "a live popover must open above a low bar, at its spell")
    runtime.editor(true)
    assert(Page.popover.points == point, "an unchanged live bar placed its popover again")
    buff.canvas.top, buff.canvas.bottom = 700, 660
    runtime.editor(true)
    point = Page.popover.points
    assert(Page.popover:IsShown() and #point == 1 and point[1][1] == "TOPLEFT" and point[1][2] == buff.canvas
        and point[1][3] == "BOTTOMLEFT" and point[1][5] < 0, "a popover must follow its live bar to the side with room")
    buff.canvas.top, buff.canvas.bottom = 160, 120
    runtime.editor(true)
    local entries = Page.Entries
    Page.Entries = function() return {} end
    ui.grid.valid = false
    ui.grid:Refresh()
    assert(Page.popover:IsShown(), "a live HUD spell may be absent from the list grid")
    Page.Entries, ui.grid.valid = entries, false
    assert(Page.SelectSpec(266) and not buff.hits[1]:IsVisible() and not Page.popover:IsShown(),
        "an offline specialization must release the live hit targets")
    assert(Page.SelectSpec(nil) and runtime.Surface("buf") == buff and buff.hits[1]:IsVisible(),
        "returning to the live spec must reuse the HUD controls")
    cursorX, cursorY = 100, 100
    Fire(buff.hits[1], "OnMouseDown", "LeftButton")
    cursorX = 125
    Fire(buff.drag.host, "OnUpdate", 0.01)
    assert(buff.drag.active)
    runtime.hud.buf.count = 0
    runtime.editor(true)
    assert(not buff.drag.active and not buff.drag.host.scripts.OnUpdate and buff.plus:IsVisible(),
        "releasing a live target must end its drag while the bar stays editable")
    runtime.hud.buf.count = nil
    runtime.editor(true)

    -- A live spell dragged onto another live bar of its family moves there:
    -- before the spell it is dropped on, or last on the bar's + tile. A bar
    -- of the other family takes nothing, and no hover tip opens mid-drag.
    local utiOn, move, moves = Config().uti_on, Page.MoveEntry, {}
    Config().uti_on = true
    runtime.editor(true)
    local essential, utility = assert(runtime.Surface("ess")), assert(runtime.Surface("uti"))
    Page.MoveEntry = function(...) moves[#moves + 1] = { ... }; return true end
    local function LiveDrag(over)
        cursorX, cursorY = 100, 100
        Fire(essential.hits[1], "OnMouseDown", "LeftButton")
        cursorX = 150
        over.mouseOver = true
        Fire(essential.drag.host, "OnUpdate", 0.01)
        return essential.drag
    end
    buff.hits[1].mouseOver = true
    local drag = LiveDrag(buff.canvas)
    assert(drag.active and drag.dropSlot == nil and drag.dropHit == nil and not drag.marker:IsShown(),
        "a cooldown must not target a live buff bar")
    Fire(essential.hits[1], "OnMouseUp", "LeftButton")
    assert(#moves == 0 and not drag.active, "a drop off every matching bar moved a spell")
    buff.canvas.mouseOver, buff.hits[1].mouseOver = false, false
    local dropOn = utility.hits[1]
    dropOn.cx, dropOn.cy, dropOn.mouseOver = 200, 100, true
    drag = LiveDrag(utility.canvas)
    Fire(dropOn, "OnEnter")
    assert(drag.dropSlot == "uti" and drag.dropUi == utility and drag.dropHit == dropOn and drag.marker:IsShown()
        and not dropOn.hover:IsShown(), "another live bar must take the drag at its spell")
    Fire(essential.hits[1], "OnMouseUp", "LeftButton")
    assert(#moves == 1 and moves[1][1] == "b1" and moves[1][2] == "uti" and moves[1][3] == "b4"
        and Page.previewDragging == nil, "a drop on a live spell must move the spell before it")
    dropOn.mouseOver = false
    drag = LiveDrag(utility.plus)
    assert(drag.dropSlot == "uti" and drag.dropHit == utility.plus, "the live + tile must take the drag")
    Fire(essential.hits[1], "OnMouseUp", "LeftButton")
    assert(#moves == 2 and moves[2][2] == "uti" and moves[2][3] == nil, "a drop on the live + tile must append")
    utility.plus.mouseOver, utility.canvas.mouseOver = false, false
    Page.MoveEntry, Config().uti_on = move, utiOn
    runtime.editor(true)

    Config().c6_on = true
    runtime.hud.c6.anchor.right = UIParent:GetWidth() - 2
    runtime.editor(true)
    local empty = assert(runtime.Surface("c6"))
    assert(empty.plus:IsVisible() and empty.plus.points[1][1] == "RIGHT", "the add button must stay on screen")
    empty.canvas.left, empty.canvas.top, empty.canvas.bottom, empty.plus.left = 900, 200, 170, 1200
    Click(empty.plus, "LeftButton")
    local picker = assert(Page.picker)
    assert(Page.selected == "c6" and picker:IsShown() and picker.anchor == empty.plus,
        "an empty live bar must open its own spell picker")
    assert(picker.points[1][1] == "BOTTOMLEFT" and picker.points[1][2] == empty.canvas and picker.points[1][4] == 300,
        "the live spell picker must leave its bar in sight")
    Config().c6_on = false
    runtime.editor(true)
    assert(not picker:IsShown() and not empty.plus:IsVisible(), "a hidden bar must release the live picker")
    S.editMode = true
    runtime.editor(true)
    assert(buff.canvas:GetFrameStrata() == "FULLSCREEN" and buff.hits[1]:GetFrameLevel() > 300,
        "Edit Mode movers would swallow live spell clicks")
    S.editMode = nil
    runtime.editor(true)
    assert(buff.canvas:GetFrameStrata() == "MEDIUM", "leaving Edit Mode must restore the HUD layer")
    -- Combat costs the live editor nothing: no placement and no drop lookup
    -- run; a drag in flight ends on its next frame and drops its OnUpdate;
    -- the popover closes with the released bars.
    local place, drop, liveCalls = Page.PlaceLivePopup, Page.ScreenDropTarget, 0
    local live = assert(runtime.Surface("ess"))
    cursorX, cursorY = 100, 100
    Fire(live.hits[1], "OnMouseDown", "LeftButton")
    cursorX = 150
    Fire(live.drag.host, "OnUpdate", 0.01)
    assert(live.drag.active and Page.previewDragging, "live drag did not start")
    Page.PlaceLivePopup = function(...) liveCalls = liveCalls + 1; return place(...) end
    Page.ScreenDropTarget = function(...) liveCalls = liveCalls + 1; return drop(...) end
    combat = true
    Fire(live.drag.host, "OnUpdate", 0.01)
    assert(liveCalls == 0 and not live.drag.active and live.drag.host.scripts.OnUpdate == nil
        and Page.previewDragging == nil, "combat must end a live drag without work")
    combat = false
    Click(buff.hits[1], "LeftButton")
    assert(Page.popover:IsShown() and Page.popover.liveCanvas == buff.canvas, "live popover did not open")
    liveCalls = 0
    combat = true
    runtime.editor(false)
    Fire(buff.hits[1], "OnEnter")
    runtime.editor(true)
    assert(not buff.hits[1]:IsVisible() and not buff.plus:IsVisible(), "combat must hide the live editor")
    assert(liveCalls == 0 and not Page.popover:IsShown() and not buff.hits[1].hover:IsShown(),
        "combat ran live editor work")
    Page.PlaceLivePopup, Page.ScreenDropTarget = place, drop
    combat = false
    runtime.editor(true)
    assert(runtime.Surface("buf") == buff and buff.hits[1]:IsVisible(), "regen must restore the active HUD editor")
    Config().buf_on, Config().c6_on = buffOn, emptyOn
    Page.selected, Page.targetSpec, Page.spellSpecScope = slot, target, scope
    UIParent.top = nil
    ui.previewBody:Hide()
end

------------------------------------------------------------------ WoW Forever talent groups
-- One specialization per class in two talent groups: two large choices in
-- place of the specialization list, only what the character can use (the
-- secondary group once dual specialization is learned), a dot on the group
-- active in the game, the secondary group opened the first time as a copy of
-- the primary one, and a spell picker that offers only usable spells.
do
    local slot, target, scope = Page.selected, Page.targetSpec, Page.spellSpecScope
    local lists, specGroups, wasForever = Config().listsData, 1, Suite.Client.isForever
    GetNumSpecGroups = function() return specGroups end
    Suite.Client.isForever = true
    Page.targetSpec = nil
    Config().listsData = assert(CDM.Codec.EncodeLists({ v = 1, specs = { [62] = { c1 = { "s133" } } } }))
    local body = CreateFrame("Frame", nil, UIParent)
    local forever = { width = 720, ctx = ctx, previewBody = body, strip = CreateFrame("Frame", nil, body) }
    Page.BuildTargetPicker(forever, body)
    local primary, secondary = assert(forever.groups and forever.groups[1]), forever.groups[2]
    assert(not forever.specPicker and primary.text == "Primary" and secondary.text == "Secondary",
        "Forever must offer the talent groups as two large choices")
    Page.PaintTargetPicker(forever)
    local own = Page.ClassSpecs({})
    assert(primary:IsShown() and primary.active and primary.live:IsShown() and not secondary:IsShown()
        and #own == 3 and own[1] == 62 and not Page.SelectSpec(50062),
        "a secondary group without dual specialization is not offered")
    specGroups = 2
    Page.PaintTargetPicker(forever)
    assert(secondary:IsShown() and not secondary.active and not secondary.live:IsShown(), "dual specialization offers the secondary group")
    Click(secondary, "LeftButton")
    Page.PaintTargetPicker(forever)
    local id, name = Page.Spec()
    local seeded = CDM.Codec.DecodeLists(Config().listsData)
    assert(id == 50062 and name == "Spec 62 - Secondary" and Page.ForeignSpec() and secondary.active and not primary.active
        and primary.live:IsShown() and seeded.specs[50062].c1[1] == "s133" and seeded.specs[62].c1[1] == "s133",
        "the secondary group opens as a copy of the primary one, offline")
    seeded.specs[50062].c1 = { "i5512" }
    Config().listsData = assert(CDM.Codec.EncodeLists(seeded))
    Click(primary, "LeftButton")
    Click(secondary, "LeftButton")
    assert(CDM.Codec.DecodeLists(Config().listsData).specs[50062].c1[1] == "i5512", "a group with its own lists is never copied over")
    Click(primary, "LeftButton")
    -- The copy happens once: a copied choice or list the player clears stays cleared when the group opens again.
    do
        local listsData, spellsData = Config().listsData, Config().spellsData
        Config().listsData, Config().spellsData = "", ""
        assert(Page.SetSpellField("s133", "readyGlow", true))
        Click(secondary, "LeftButton")
        assert(Page.OwnSpellFields("s133").readyGlow and Page.ResetSpell("s133"), "the primary choice was not copied")
        Click(primary, "LeftButton")
        Click(secondary, "LeftButton")
        assert(not Page.OwnSpellFields("s133"), "a cleared copy of the primary choice came back")
        Click(primary, "LeftButton")
        assert(Page.OwnSpellFields("s133").readyGlow, "clearing the secondary choice changed the primary one")
        Config().listsData = assert(CDM.Codec.EncodeLists({ v = 1, specs = { [62] = { c1 = { "s133" } } } }))
        Config().spellsData = ""
        Click(secondary, "LeftButton")
        local own = CDM.Codec.DecodeLists(Config().listsData)
        assert(own.specs[50062].c1[1] == "s133", "a fresh secondary group was not copied")
        own.specs[50062] = nil
        Config().listsData = assert(CDM.Codec.EncodeLists(own))
        Click(primary, "LeftButton")
        Click(secondary, "LeftButton")
        assert(not CDM.Codec.DecodeLists(Config().listsData).specs[50062], "a cleared copy of the primary list came back")
        Click(primary, "LeftButton")
        -- Older saves can have their own secondary list without any spell choices.
        Config().listsData = assert(CDM.Codec.EncodeLists({ specs = { [62] = { c1 = { "s133" } }, [50062] = { c1 = { "i5512" } } } }))
        Config().spellsData = ""
        Click(secondary, "LeftButton")
        assert(CDM.Codec.DecodeLists(Config().listsData).specs[50062].c1[1] == "i5512", "the legacy list was overwritten")
        assert(Page.ClearList("c1") and not CDM.Codec.DecodeLists(Config().listsData).specs[50062], "the legacy list did not clear")
        Click(primary, "LeftButton")
        Click(secondary, "LeftButton")
        local reopened = CDM.Codec.DecodeLists(Config().listsData)
        assert(not reopened.specs[50062] and reopened.specs[62].c1[1] == "s133", "a cleared legacy secondary list came back")
        Click(primary, "LeftButton")
        Config().listsData, Config().spellsData = listsData, spellsData
    end
    assert(Page.targetSpec == nil and Page.Spec() == 62 and not Page.ForeignSpec(), "the active group follows the game")
    runtime.specID = 50062
    Page.PaintTargetPicker(forever)
    assert(select(2, Page.Spec()) == "Spec 62 - Secondary" and secondary.active and secondary.live:IsShown()
        and not primary.live:IsShown(), "the dot follows the group active in the game")
    -- "Copy layout to other specializations" names the other group; its storage key is no game ID.
    GetSpecializationInfoByID = function(spec) if spec < CDM.SECONDARY_SPEC then return spec, "Spec " .. spec end end
    local function CopyTitle(spec)
        Page.Tools().OpenCopy(forever.strip)
        for _, item in ipairs(lastDropdown.values) do if item.value == spec then return item.text end end
    end
    assert(CopyTitle(62) == "Spec 62 - Primary" and not CopyTitle(50062), "the copy menu does not name the primary group")
    runtime.specID = 62
    assert(CopyTitle(50062) == "Spec 62 - Secondary" and not CopyTitle(62), "the copy menu does not name the second group")
    GetSpecializationInfoByID = nil
    -- Usable spells only: a known spell, a listed unknown one, never an unlisted unknown one.
    Page.Select("ess")
    Page.RebuildPicker()
    local offered = {}
    for i = 1, pick.count do
        local item = pick.items[i]
        if item and item.kind == "entry" then offered[item.key] = item.known end
    end
    assert(offered.b2 == true and offered.b3 == false and offered.b40 == nil,
        "the Forever picker must offer only usable spells and keep listed ones")
    local function CheckKnownGroupSpells()
        -- Group-derived learned spells without a native catalog row must be
        -- independently searchable; clicking one may never apply the group.
        local groupKeys, ranks = S.CooldownManagerGroupKeys, S.CooldownManagerSpellRanks
        local hammer = { 853, 5588 }
        SPELLS[853], SPELLS[5588], SPELLS[2878] = { "Hammer of Justice", 135963 }, { "Hammer of Justice", 135963 }, { "Turn Undead", 135983 }
        S.CooldownManagerGroupKeys = function()
            return { crowdcontrol = { "s853", "s2878" }, dispels = { "s5588", "s122" } }
        end
        S.CooldownManagerSpellRanks = function(spell)
            if spell == 853 or spell == 5588 then return 853, hammer end
            return spell
        end
        Config().listsData = assert(CDM.Codec.EncodeLists({ v = 1, specs = { [62] = { ess = {}, uti = { "s2878" } } } }))
        Page.RebuildPicker()
        local function SearchSpell(query)
            pick.search:SetText(query)
            Fire(pick.search, "OnTextChanged", true)
            return VisibleRows()
        end
        local found = SearchSpell("Hammer of Justice")
        assert(#found == 2 and found[2].kind == "entry" and found[2].key == "s853",
            "a learned Forever group spell missing from the catalog must be one individual result, not a bulk action")
        found = SearchSpell("5588")
        assert(#found == 2 and found[2].key == "s853", "another rank must find the same single spell")
        found = SearchSpell("122")
        assert(#found == 2 and found[2].key == "b4", "an existing native spell must not gain a duplicate fallback")
        found = SearchSpell("crowd control")
        assert(#found == 2 and found[2].kind == "group" and #found[2].keys == 2, "the explicit bulk picker still works")
        SearchSpell("hammer")
        Click(pick.rows[2], "LeftButton")
        assert(Keys("ess") == "b1,b2,b3,s853" and Keys("uti") == "s2878,b4,b5,b6", "clicking Hammer must not move Turn Undead")
        Page.targetSpec = 50062
        Page.RebuildPicker()
        assert(#SearchSpell("hammer") == 0, "active talent-group spells must not leak into an inactive group")
        Page.targetSpec = nil
        Suite.Client.isForever = false
        Page.RebuildPicker()
        assert(#SearchSpell("hammer") == 0, "Forever fallbacks must not leak into Retail")
        SearchSpell("")
        S.CooldownManagerGroupKeys, S.CooldownManagerSpellRanks = groupKeys, ranks
        SPELLS[853], SPELLS[5588], SPELLS[2878] = nil, nil, nil
        Page.RebuildPicker()
    end
    CheckKnownGroupSpells()
    local retail = false
    for i = 1, pick.count do
        local item = pick.items[i]
        if item and item.kind == "entry" and item.key == "b40" then retail = true end
    end
    assert(retail, "Retail keeps offering unlearned spells")
    Suite.Client.isForever = wasForever
    Config().listsData = lists
    GetNumSpecGroups = nil
    Page.selected, Page.targetSpec, Page.spellSpecScope = slot, target, scope
    P.Refresh()
end

------------------------------------------------------------------ runtime canvas
-- The real Preview.lua publishes what the page lays its buttons on: items
-- drawn (capped), their regions, entry keys and dim flags (unlearned or
-- sample), for icons and buff bar rows alike.
do
    local C = { EMPTY = {}, plans = {}, state = {}, entries = {}, spells = { e = {} }, views = {},
        Const = { QUESTION_ICON = 134400, KIND = CDM.KIND } }
    -- The runtime's one choice accessor (Resolve.lua): shared choices with
    -- the current specialization's on top.
    C.Choices = function() return CDM.EffectiveSpells(C.spells, C.state.specID) end
    C.Catalog = { order = {}, records = {}, RecordTexture = function() end }
    local lists = { ess = { "s1", "s2", "s3" }, bar = { "a1" }, c1 = {} }
    C.Resolve = {
        Keys = function(slot, out)
            for i = #out, 1, -1 do out[i] = nil end
            for i, key in ipairs(lists[slot] or {}) do out[i] = key end
            return out
        end,
        Describe = function(key, d) d.texture, d.name, d.known = 500, key, key ~= "s2"; return d end,
    }
    C.Resolve.PlaceKeys = C.Resolve.Keys -- no buff shares a place here
    C.Icons = {
        CreateStandalone = function(parent) return Widget("Icon", parent) end,
        StyleIcon = function(icon, view) icon.styleGen, icon.styleView = view.styleGen, view end,
        SetTexture = function(icon, texture) icon.texture = texture end,
        Apply = function(entry) entry.applied = true end,
        SetKeybind = function(entry, text) entry.keyText = text end,
    }
    C.TrackingBars = { Charges = function(icon, charges) icon.sampleCharges = charges end }
    C.Time = { SimulateCount = function(entry, count) entry.icon.sampleCount = count or entry.sampleCount end }
    C.AuraButtons = { Sample = function(parent, row, view, ov, texture, name)
        row = row or Widget("Frame", parent)
        row.ov, row.texture, row.label = ov, texture, name
        return row
    end }
    C.Layout = {
        Offsets = function(view, n, out)
            local cap = view.maxIcons
            local count = type(cap) == "number" and cap > 0 and math.min(n, cap) or n
            for i = 1, count do out[2 * i - 1], out[2 * i] = (i - 1) * 40, 0 end
            return count * 40, 36, count
        end,
        Metrics = function() return 200, 20 end,
        -- Later rows with their own size (none in these bars).
        MixedRows = function() return false end,
        -- Layout.lua's memoized show/hide, which the canvas shares.
        Shown = function(region, shown)
            if region.layShown ~= shown then
                region.layShown = shown
                if shown then region:Show() else region:Hide() end
            end
        end,
    }
    C.spells.e.s1 = { timeText = 3 }
    C.views.ess = { kind = 1, styleGen = 1, maxIcons = 2 }
    C.views.bar = { kind = 3, styleGen = 1 }
    C.views.c1 = { kind = 1, styleGen = 1 }
    local suite = setmetatable({
        CreateFrame = function(kind, _, parent) return Widget(kind, parent) end,
        CreateTexture = function(parent) return Widget("Texture", parent) end,
        CreateFontString = function(parent) return Widget("FontString", parent) end,
    }, { __index = function() return Noop end })
    local chunk = assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Preview.lua"))
    chunk("MSUF_Suite_CooldownManager", { NS = { IsCombatLocked = function() return false end }, Suite = suite, CDM = C })
    local stage = Widget("Frame")
    local holder = assert(C.Preview.Render(stage, "ess", 400, 100), "canvas missing")
    assert(holder.count == 3 and holder.kind == 1 and holder.items == holder.icons and holder.items[3].shown
        and holder.keys[1] == "s1" and holder.keys[2] == "s2" and holder.keys[3] == "s3"
        and holder.dim[1] == false and holder.dim[2] == true, "the canvas must publish its items, keys and dim flags")
    assert(holder.fakes[1].applied and holder.fakes[1].ov == C.spells.e.s1
        and holder.fakes[1].keyText == "1" and holder.icons[1].sampleCharges.maxCharges == 3
        and holder.icons[1].sampleCount == 3,
        "preview must pass spell choices, keybind, charge and stack samples through the shared painters")
    assert(C.Preview.Render(stage, "bar", 400, 100) == holder and holder.kind == 3 and holder.items == holder.rows
        and holder.count == 1 and holder.keys[1] == "a1" and holder.keys[2] == nil and holder.dim[2] == nil,
        "buff bars publish their rows, and stale keys are cleared")
    C.Preview.Render(stage, "c1", 400, 100)
    assert(holder.count == 3 and holder.items == holder.icons and holder.keys[1] == false and holder.keys[3] == false
        and holder.dim[1] and holder.dim[3], "an empty bar publishes its sample icons as dimmed placeholders")
    -- A choice only this specialization has reaches the canvas as the live
    -- bars read it.
    C.spells = { e = C.spells.e, s = { [62] = { s2 = { timeText = 2 }, s1 = { stackText = 3 } } } }
    C.state.specID = 62
    C.Preview.Render(stage, "ess", 400, 100)
    assert(holder.fakes[2].ov.timeText == 2 and holder.fakes[1].ov.stackText == 3 and holder.fakes[1].ov.timeText == 3,
        "the canvas must use the choices in effect for this specialization")
    C.Preview.Release(stage)
end
for key in pairs(_G) do
    if not globalsBefore[key] then error("options page created global " .. tostring(key)) end
end
-- Copy to all specs on an entry of a shared group: its one list already
-- applies to every specialization, so nothing is written (no unused
-- per-specialization list, no entry taken off another bar elsewhere).
do
    local before, share = Config().listsData, Config().c1_shareContents
    Config().c1_shareContents = true
    Config().listsData = assert(CDM.Codec.EncodeLists({ shared = { c1 = { "s133" } },
        specs = { [63] = { ess = { "s133" } } } }))
    local data = Config().listsData
    local ok, count = Page.CopyToSpecs("c1", "s133")
    assert(ok and count == 0 and Config().listsData == data, "copying a shared group's entry rewrote the lists")
    local lists = CDM.Codec.DecodeLists(Config().listsData)
    assert(lists.specs[63].ess[1] == "s133" and not lists.specs[63].c1 and not (lists.specs[64] and lists.specs[64].c1),
        "a shared group's copy took the entry off another specialization's bar")
    Config().listsData, Config().c1_shareContents = before, share
end
-- Row labels are plain literals: the locale extraction cannot see a label
-- picked out of a table at runtime, so such a label stays English in every
-- language. The talent and spell condition rows are translated everywhere.
do
    local handle = assert(io.open(root .. "/MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerPopoverFields.lua", "rb"))
    local text = handle:read("*a")
    handle:close()
    assert(not text:find("label%s*=%s*%(") and not text:find("Label%s*=%s*%("),
        "a popover label is picked out of a table at runtime; the locale extraction cannot see it")
    local conditions = {}
    for _, field in ipairs(Page.FIELDS) do
        if field.key:find("^requireSpell") or field.key:find("^excludeSpell") then conditions[#conditions + 1] = field.label end
    end
    assert(#conditions == 6, "six talent and spell condition rows")
    for _, locale in ipairs({ "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
        local pack = assert(io.open(root .. "/MSUF_Suite/Locales/" .. locale .. ".lua", "rb"))
        local body = pack:read("*a")
        pack:close()
        for _, label in ipairs(conditions) do
            assert(body:find('T("' .. label .. '", "', 1, true), locale .. " lacks the row label " .. label)
        end
    end
end
-- The centered-first option must be available on the standard Buffs bar
-- and custom buff-icon bars, while timer bars remain excluded.
do
    assert(CDM.KEYS.buf.centerFirst and Page.Relevant("buf", "centerFirst"),
        "Standard Buffs must expose the centered-first option")
    local key = CDM.KEYS.c1.kind
    local saved = Config()[key]
    assert(Page.Relevant("ess", "maxIcons") and not Page.Relevant("buf", "maxIcons"), "only cooldowns have an icon cap")
    Config()[key] = CDM.KIND.AURA_ICON
    assert(not Page.Relevant("c1", "maxIcons"), "custom buff icon bars must track all selections")
    assert(Page.Relevant("c1", "centerFirst"), "Custom buff icons must expose centered-first")
    Config()[key] = CDM.KIND.AURA_BAR
    assert(not Page.Relevant("c1", "centerFirst"), "Aura timer bars cannot use centered-first icons")
    assert(not Page.Relevant("c1", "maxIcons"), "custom timer bars must track all selections")
    Config()[key] = CDM.KIND.COOLDOWN
    assert(Page.Relevant("c1", "maxIcons"), "switching back to cooldowns must restore the limit control")
    Config()[key] = saved
end
-- Each page file keeps real headroom below Lua 5.1's 200 locals per chunk.
for _, file in ipairs({ "CooldownManagerData", "CooldownManagerBars", "CooldownManagerWidgets", "CooldownManagerPicker", "CooldownManagerPopover",
    "CooldownManagerPreviewIcons", "CooldownManagerScreen", "CooldownManagerPreview", "CooldownManager" }) do
    local handle = assert(io.open(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", file) .. ".lua", "rb"))
    local names = 0
    for line in handle:read("*a"):gmatch("[^\r\n]+") do
        local list = line:match("^local function ([%w_]+)") or line:match("^local ([%w_, ]+)=") or line:match("^local ([%w_]+)%s*$")
        if list then names = names + select(2, list:gsub("[%w_]+", "")) end
    end
    handle:close()
    assert(names <= 140, file .. ".lua declares " .. names .. " top-level locals")
end

-- Custom phrases stay enabled only in private copies.
do
    local data = { e = { b1 = { tts = true, ttsText = "Cast" }, b2 = { tts = true }, b3 = { tts = true } },
        s = { [62] = { b1 = { tts = true, ttsText = "" }, b2 = { ttsText = "Move", tts = false }, b4 = { tts = true } },
            [63] = { b4 = { ttsText = "Watch out" } } } }
    local text = assert(CDM.Codec.EncodeSpells(data))
    local sample = { suite = { schema = 1, modules = { cooldownManager = { spellsData = text } } } }
    local function Import(shared)
        local profile = assert(Suite.ProfileIO.PrepareTable(sample, shared))
        return CDM.Codec.DecodeSpells(profile.suite.modules.cooldownManager.spellsData)
    end
    local own, foreign = Import(false), Import(true)
    assert(own.e.b1.ttsText == "Cast" and own.e.b1.tts and own.s[62].b1.tts, "preserve personal phrases")
    assert(foreign.e.b1.ttsText == "Cast" and not foreign.e.b1.tts and foreign.e.b3.tts, "preserve ordinary spoken names")
    foreign.s[62].b1.ttsText, foreign.s[62].b2.tts = nil, nil
    local afterReset = CDM.EffectiveSpells(foreign, 62)
    assert(not afterReset.b1.tts and not afterReset.b2.tts, "reset of either override must not make imported phrases audible")
    assert(foreign.s[62].b4.tts, "an unrelated specialization lost its spoken name")
    foreign.e.b4 = { tts = true }
    assert(CDM.EffectiveSpells(foreign, 63).b4.tts == false, "shared speech opt-in must not enable a hidden imported phrase")
end

print("Suite cooldown manager options: registration, template coverage, selected-bar keys, name commits, attach targets and loops, Basics with the module rules and the bar choice, Basics, Text rules, exactly-once coverage, tile memo, list edits with Undo, picker, popover (text rows, row help, header actions), preview editor (hover, click, middle-click, drag, +, samples, buff bars, marks, write memo), stack options, Track on, buff glow styles, Blizzard sounds, bar reuse with Undo, bar actions (copy, reset, hide, rename, delete), page reset with history, greyed reasons, preview drag, simulation, layouts, combat refusal, teardown and the runtime canvas contract passed")
