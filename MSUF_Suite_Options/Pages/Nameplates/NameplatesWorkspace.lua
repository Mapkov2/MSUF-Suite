local _, P = ...
local Tr, HM = P.Tr, P.HM
local PAGE, ID = "suite_nameplates", "nameplates"
local LOOK_BLIZZARD = 2
-- The plate type of the Nameplates page: the type selector in the top bar,
-- "Copy Enemy to…", the gates of the page's settings and the name options
-- that differ by type. The page is the editor (plan D1): it has no accordion
-- sections to filter any more.
local Workspace = {}
P.NameplatesWorkspace = Workspace

local ORDER = { "enemy", "neutral", "friendly", "friendlyNpc" }
local LABELS = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly",
    friendlyNpc = "Friendly NPC" }
local SIDES = { enemy = "enemy", neutral = "enemy", friendly = "friendly", friendlyNpc = "friendly" }
local X = P.Suite.NameplateExtensions
local PRIMARY_KINDS = { enemy = "enemyNpc", neutral = "neutralNpc", friendly = "friendlyPlayer", friendlyNpc = "friendlyNpc" }
local COPY_CATEGORIES = {
    { key = "dimensions", label = "Health bar dimensions" }, { key = "style", label = "Style" },
    { key = "text", label = "Text" }, { key = "cast", label = "Castbar" },
    { key = "status", label = "Status icons" }, { key = "positions", label = "Position" },
    { key = "visibility", label = "Visibility" }, { key = "opacity", label = "Opacity" },
    { key = "range", label = "Range check" }, { key = "clicks", label = "Click area" },
    { key = "auras", label = "Auras" },
}
local current = "enemy"
-- The tab shown: ALL (All nameplates: looks and every plate type at once, NameplatesLooks.lua) or the plate type.
-- Open a single plate first. Only the explicit All tab needs setup profiles and the multi-plate scene.
local ALL, PERSONAL = "all", "personal"
local tab
Workspace.ALL = ALL
function Workspace.Tab() return tab or current end

local nameOptions = {
    enemy = { "enemyCenterName", "enemyPlateNameClassColor", "enemyPlateNameTypeColor", "enemyExtraTextTitle" },
    neutral = { "neutralCenterName", "neutralPlateNameTypeColor", "neutralExtraTextTitle" },
    friendly = { "friendlyCenterName", "friendlyNameClassColor" },
    friendlyNpc = { "friendlyNpcCenterName", "friendlyNpcPlateNameTypeColor", "friendlyNpcExtraTextTitle" },
}
local nameOptionScopes = {}
for scope, keys in pairs(nameOptions) do
    for _, key in ipairs(keys) do nameOptionScopes[key] = scope end
end

function Workspace.NameOptionScope(key) return nameOptionScopes[key] end

function Workspace.ActiveNameRules(rules)
    if not Workspace.ui then return rules end
    local active = {}
    for _, rule in ipairs(rules) do
        local scope = nameOptionScopes[rule.key]
        if not scope or scope == current then active[#active + 1] = rule end
    end
    return active
end

function Workspace.AddNameOptions(keys, scopes)
    for _, scope in ipairs(ORDER) do
        if scopes[scope] then
            for _, key in ipairs(nameOptions[scope]) do keys[#keys + 1] = key end
        end
    end
end

function Workspace.NameOptionRows(ctx, card, top, width, sectionId, byKey, entries)
    local ui = Workspace.ui
    local bottom = top
    for _, scope in ipairs(ORDER) do
        local rules = {}
        for _, key in ipairs(nameOptions[scope]) do
            if byKey[key] then rules[#rules + 1] = byKey[key] end
        end
        if #rules > 0 then
            local rowTop = ui and top or bottom
            local rows = CreateFrame("Frame", nil, card)
            rows:SetPoint("TOPLEFT", card, "TOPLEFT", 0, rowTop)
            local offset, controls = P.RuleGrid(ctx, rows, PAGE, ID, rules, 0, width, nil, sectionId, 1)
            rows:SetSize(width + 32, -offset)
            for _, entry in ipairs(controls) do entries[#entries + 1] = entry end
            if ui then
                ui.nameOptionRows[rows] = scope
                rows:SetShown(current == scope)
            end
            bottom = math.min(bottom, rowTop + offset)
        end
    end
    return bottom
end

function Workspace.Side() return SIDES[current] end
function Workspace.Kind() return current end
function Workspace.Label(kind) return LABELS[kind] or LABELS[current] end

-- Sections whose settings the Style category copies as a whole, and the ones whose field names pick the category.
local STYLE_SECTIONS = { plateNameOnly = true, plateHighlightPatterns = true, barGradients = true, nativeTextures = true,
    barAbsorbs = true, highlightBorders = true, signals = true, roleColors = true, enemyColors = true, threatDetail = true,
    combatExtensions = true, plateHealthDisplay = true, aggroHealth = true }
local FIELD_SECTIONS = { plateStatus = true, castbar = true, castPresentation = true, castExtensions = true,
    plateTextDisplay = true, nameText = true, frameOutline = true, enemyPower = true, plateExtras = true }
-- The plate type's own settings in General; its other settings there are shared or Blizzard's.
-- The look goes with the copy, else writing its sizes and colors turns the target's look to Custom.
-- *SkinEnabled stays: it turns the type on or off, and on friendly types it is Blizzard's visibility (Bindings.lua).
local GENERAL_FIELDS = { Look = "style", LevelAppearance = "style", BarGeometry = "dimensions",
    PlateSize = "dimensions", AuraClickthrough = "auras" }
-- Sections of icons beside the plate: their X and Y are positions, the rest status icons.
local ICON_SECTIONS = { plateExtraText = true, plateIdentity = true, platePvpMarkers = true }

-- The copy category of a setting; field is its name without the plate type ("BorderSize"). Every plate type has
-- its own settings, so a category copies between any two types.
local function CopyCategory(rule, field)
    local section = rule.section or ""
    -- Aura rows (auraEnemyDots, auraNeutralCustom1 ...), their display, colors, spell lists and unit flags.
    if section == "auras" or section:match("^aura%u") then return "auras" end
    if STYLE_SECTIONS[section] then return "style" end
    if section == "general" then return GENERAL_FIELDS[field] end
    if section == "plateOpacity" then return "opacity" end
    if section == "plateNameDisplay" or section == "plateLabels" then return "text" end
    if section == "plateInteraction" or section == "plateExtras" then
        if field:match("^Range") then return "range" end
        if field:match("^Clickbox") or field == "PlateClickThrough" then return "clicks" end
        if section == "plateInteraction" then return end
    end
    if ICON_SECTIONS[section] then return field:match("[XY]$") and "positions" or "status" end
    if field:match("^Health[WH].*Delta$") then return "dimensions" end
    -- The side sections hold settings of both types of the side (friendly target arrows sit in "enemy").
    if FIELD_SECTIONS[section] or section == "enemy" or section == "friendly" then
        if field:match("Offset[XY]$") or field:match("^FocusMarker[XY]$") or field == "TargetClassResourceY" then return "positions" end
        if field:match("^Cast") then return "cast" end
        if section == "plateStatus" or field:match("^Raid") then return "status" end
        if section == "plateTextDisplay" or section == "nameText" or field:match("^Name") or field:match("^HealthText")
            or field == "TextOutline" or field == "TextShadow" or field == "TextEnabled" or field == "CustomFont"
            or field:match("^PowerText") then
            return "text"
        end
        return "style"
    end
end

local function CopyRule(values, from, to)
    local spec = P.catalog[ID]
    local source, target = spec.rules[from], spec.rules[to]
    -- A dropped control can still have a stored value or a default on either tab.
    if not (source and target) or source.cvar or target.cvar
        or P.NameplatesRegistry.Dropped(from) or P.NameplatesRegistry.Dropped(to)
        or not spec.controlAvailable(source) or not spec.controlAvailable(target) then return end
    local value = P.Get(ID, from)
    if type(value) == "number" and (source.choices or target.choices) then
        local choice = source.choices and source.choices[value]
        value = nil
        for index, label in ipairs(choice and target.choices or {}) do
            if choice == label then value = index break end
        end
    end
    -- The store's own check (type, text, range clamp): one value it refuses would refuse the whole copy.
    if value == nil then return end
    value = P.S.CheckProfileValue(target, value)
    if value == nil then return end
    values[to] = value
    return true
end

local function CopyContext(values, source, target, selected)
    local function CopyKind(from, to)
        for _, field in ipairs(X.ContextFields) do
            if selected[field == "Opacity" and "opacity" or "visibility"] then CopyRule(values, from .. field, to .. field) end
        end
    end
    CopyKind(source == "enemy" and target == "friendly" and "enemyPlayer" or PRIMARY_KINDS[source], PRIMARY_KINDS[target])
    if target == "enemy" then CopyKind(PRIMARY_KINDS[source], "enemyPlayer") end
    if selected.visibility then CopyRule(values, X.ContextKeys[source], X.ContextKeys[target]) end
end

-- A source key's name without its plate type and the same setting's key on the target type; aura rows carry the
-- type after "aura" (auraNeutralDotsScale: "AuraDotsScale", auraEnemyDotsScale). The target key must belong to the
-- target type: friendly + "NpcScale" is a Friendly NPC key.
local Kinds = P.Suite.NameplateKinds
local function Twin(key, source, target)
    if Kinds.KindOf(key) ~= source then return end
    local field, twin
    if key:sub(1, #source) == source then
        field = key:sub(#source + 1)
        twin = target .. field
    else
        field = key:sub(5 + #Kinds.AuraToken[source])
        twin, field = "aura" .. Kinds.AuraToken[target] .. field, "Aura" .. field
    end
    if Kinds.KindOf(twin) == target then return field, twin end
end

function Workspace.CopyValues(source, target, selected)
    local values, available = {}, {}
    if not SIDES[source] or not SIDES[target] or source == target then return values, available end
    local rules = P.catalog[ID].rules
    for key, rule in pairs(rules) do
        local field, twin = Twin(key, source, target)
        local category = field and CopyCategory(rule, field)
        local candidate = category and rules[twin]
        if selected[category] and candidate and CopyCategory(candidate, field) == category
            and CopyRule(values, key, twin) then
            available[category] = true
        end
    end
    if target == "neutral" and values.neutralPlateNameOnly ~= nil then values.neutralNameOnlyMode = 1 end
    if source == "neutral" and X.NeutralNameSplit(P.S.Config(ID)) then values[target .. "PlateNameOnly"] = nil end
    CopyContext(values, source, target, selected)
    available.visibility, available.opacity = selected.visibility, selected.opacity
    return values, available
end

local function Refuse(text)
    if P.M.ShowStatusFeedback then P.M.ShowStatusFeedback(Tr(text), "warning", 2) end
    return false
end

local function ApplyCopy(source, target, selected, owner)
    if P.Combat() then return Refuse("Not available in combat.") end
    if (owner or source) ~= current then return false end
    local values = Workspace.CopyValues(source, target, selected)
    local lookKey = Kinds.Key(target, "look")
    local look = values[lookKey]
    for key, value in pairs(values) do
        if P.Get(ID, key) == value then values[key] = nil end
    end
    if not next(values) then return Refuse("Nothing was copied.") end
    local label = P.M.HistoryStepLabel and P.CopyStepLabel(ID, values, Tr(LABELS[target]))
    -- An explicitly copied look prevents Custom, but only changed fields count towards the undo label.
    if look ~= nil then values[lookKey] = look end
    return P.SetMany(ID, values, label)
end

local function AttachCopy(ctx, head, button)
    HM.SkipHistoryCheckpoint(button)
    local selected, all, available, source, target = {}, {}, {}, nil, nil
    for _, category in ipairs(COPY_CATEGORIES) do selected[category.key], all[category.key] = true, true end
    local function SetTarget(key)
        target = key
        local _, supported = Workspace.CopyValues(source, target, all)
        available = supported
    end
    local shared = P.M.UnitSectionsShared
    if not (shared and shared.MakeScopeCopyPopup) then
        button:SetScript("OnClick", function(anchor)
            local from = current
            if P.Combat() then return Refuse("Not available in combat.") end
            P.ContextMenu(anchor, function(_, menu)
                for _, scope in ipairs(ORDER) do
                    if scope ~= from then
                        menu:CreateButton(Tr(LABELS[scope]), function()
                            P.Confirm("nameplates.copyAppearance", Tr("Copy appearance and positions to %s?"):format(Tr(LABELS[scope])),
                                function() ApplyCopy(from, scope, selected) end)
                        end)
                    end
                end
            end)
        end)
        return
    end
    local popup = shared.MakeScopeCopyPopup(button, {
        controlDomain = "suite", controlPageKey = ctx.key, controlPath = "nameplates.copy", width = 460,
        targetWidth = 132, categoryWidth = 184, categoryColumnWidth = 215,
        copyTitle = Tr("Nameplates"),
        onPair = function(from, to) available = select(2, Workspace.CopyValues(from, to, all)) end,
        categories = COPY_CATEGORIES, scopes = selected, targets = ORDER,
        sourceKey = function() return source end, sourceLabel = function(key) return Tr(LABELS[key]) end,
        targetLabelText = function(key) return LABELS[key] end, selectedTarget = function() return target end,
        isTargetVisible = function(key, from) return key ~= from end, onTargetClick = SetTarget,
        isCategoryAvailable = function(key) return available[key] == true end,
        runLabel = "Copy selected", runWidth = 128,
        onRun = function(api, panel)
            local from, to = source, target
            if api and api.from then from, to = api.source, api.target end
            if ApplyCopy(from, to, selected, source) then
                if P.M.ShowStatusFeedback then P.M.ShowStatusFeedback(Tr("Copied to %s"):format(Tr(LABELS[to])), "ok", 1.8) end
                panel:Hide()
            end
        end,
    })
    button:SetScript("OnClick", function(anchor)
        if P.Combat() then return Refuse("Not available in combat.") end
        source = current
        if not target or target == source then
            for _, scope in ipairs(ORDER) do if scope ~= source then target = scope break end end
        end
        SetTarget(target)
        popup.Show(anchor)
    end)
    head:HookScript("OnHide", popup.Hide)
    return popup
end

local function PickTab(kind)
    if P.Combat() or not Workspace.Select(Workspace.ui, kind) then return end
    if kind == "enemy" or kind == "friendly" then
        P.NameplatesNav.SelectPart(kind == "enemy" and "health" or "name", { show = true })
    end
end

function Workspace.PickTab(kind)
    return HM.Navigate(PickTab, kind)
end

function Workspace.Open(kind)
    if Workspace.ui then return HM.Navigate(Workspace.Select, Workspace.ui, kind) end
    if kind == ALL or kind == PERSONAL then tab = kind return true end
    if LABELS[kind] then current, tab = kind, kind return true end
end

-- Skin settings act only through a nameplate look other than Blizzard, and
-- enemy and friendly ones only while that side is skinned. These keys are
-- Blizzard settings that apply under any look (CVars.lua Names) or only
-- change the preview.
local SKIN_SECTIONS = { enemy = "enemy", roleColors = "enemy", enemyColors = "enemy", friendly = "friendly",
    castbar = true, auras = true, signals = true, auraColors = true, auraDisplay = true, barAbsorbs = true, plateExtras = true,
    plateHighlightPatterns = true }
local ANY_LOOK = { friendlyNamesOnly = true, friendlyNameClassColor = true, friendlyRealm = true,
    enemyPreviewRole = true }
local LOOK_REASON = "Choose a nameplate look other than Blizzard under Look."
local SIDE_REASONS = { enemy = "Skin enemy nameplates", friendly = "Skin friendly nameplates" }
local OUTLINE_FIELDS = { Size = true, Style = true, Color = true }

-- Blizzard controls shared by several plate types (CVars.lua): they act while any plate, or any hostile one, is skinned.
-- A setting of every type that only its name ties to one (enemyCastEnabled) needs no entry (SharedLook).
local SHARED_LOOKS = {
    enemyTextMode = "hostile", enemyRarityIcon = "hostile", enemyNpcAuraMode = "hostile",
    enemyNpcBuffs = "hostile", enemyNpcDebuffs = "hostile", enemyNpcControl = "hostile",
    auraScaleMode = "any", auraScalePercent = "any", auraDebuffPadding = "any",
    softTargetEnemy = "any", softTargetFriend = "any", softTargetInteract = "any", softTargetIconGate = "any",
    threatSignalMode = "hostile", threatFlash = "hostile", threatHighlight = "hostile",
}
local function SharedLook(key)
    local Registry = P.NameplatesRegistry
    if SHARED_LOOKS[key] or not Registry.ScopeOf(key) then return SHARED_LOOKS[key] end
    local _, bits = Registry.Setting(key)
    return bits == Registry.AllBits() and "any"
end
local function Skinned(key, scope)
    local group, setting = SharedLook(key), P.NameplatesPreviewState.Setting
    if not group then return setting(scope, "look") ~= LOOK_BLIZZARD end
    return setting("enemy", "look") ~= LOOK_BLIZZARD or setting("neutral", "look") ~= LOOK_BLIZZARD or group == "any"
        and (setting("friendly", "look") ~= LOOK_BLIZZARD or setting("friendlyNpc", "look") ~= LOOK_BLIZZARD)
end

-- The reason a key of a plate type cannot be edited now (its own settings: outline, highlights, cast width), or nil.
local function OwnReason(key, rule, scope, side)
    local Style, Stored = P.Suite.NameplateStyle, P.NameplatesRegistry.Stored
    local field = key:match("^" .. scope .. "Border(%u%a*)$")
    if field and OUTLINE_FIELDS[field] and not Style.CustomOutlineEnabled(P.S.Config(ID), scope) then
        local outlineKey = side and P.Suite.NameplateKinds.Key(scope, side .. "OutlineMode")
        return Tr("Choose %s for \"%s\"."):format(Tr("Custom"), Tr("Frame outline")), outlineKey, "choice"
    end
    local base = key:sub(#scope + 1)
    if base == "MouseoverBorderSize" then
        local view = P.NameplatesPreviewState.View(scope)
        local enabled, material = Style.NameplateShapeSettings(Style.BarSettings(view, not view.barsOverride and Style.SharedBars()))
        if enabled and (side == "enemy" or type(material) == "table") then
            return Tr("Rounded and slanted bars have a fixed border thickness.")
        end
    end
    local border = base == "SelectionTargetColor" and not P.Get(ID, Stored(scope, "enemyHighlightTarget")) and "Target border"
        or base == "SelectionFocusColor" and not P.Get(ID, Stored(scope, "enemyHighlightFocus")) and "Focus border"
    if border and P.Get(ID, Stored(scope, "enemySelectionBorder")) ~= 2 then
        return Tr("Turn on %s, or choose %s for \"%s\"."):format(Tr(border), Tr("Custom colors"), Tr("Target and focus border")),
            Stored(scope, "enemySelectionBorder"), "choice"
    end
    if rule.castWidthMode and P.Get(ID, scope .. "CastWidthMode") ~= rule.castWidthMode then
        return Tr("Select the matching Width mode."), scope .. "CastWidthMode", "choice"
    end
end

P.Gates[ID] = function(rule, key)
    local scope = P.NameplatesRegistry.ScopeOf(key)
    local side = scope and SIDES[scope]
    local skin = SKIN_SECTIONS[rule.section]
    if rule.section == "plateNameOnly" then skin = SIDES[key:match("^(%l%a*)CenterName$")] end
    if rule.section == "highlightBorders" then skin = true end
    if rule.section == "frameOutline" then skin = side end
    if key:match("PlateSize$") then skin = side end
    if scope then
        local reason, needKey, isOff = OwnReason(key, rule, scope, side)
        if reason then return false, reason, needKey, isOff end
    end
    if scope and key == scope .. "HighlightAggroColor"
        and not P.Suite.NameplateStyle.AggroHighlightEnabled(P.NameplatesPreviewState.View(scope)) then
        return false, Tr("Turn on \"%s\" to change this."):format(Tr("Aggro")), scope .. "HighlightAggro", false
    end
    if rule.section and (rule.section:match("^auraEnemy") or rule.section:match("^auraNeutral")) then skin = "enemy" end
    if rule.section and rule.section:match("^auraFriendly") then skin = "friendly" end
    if rule.section == "plateTextDisplay" or rule.section == "plateLabels"
        or rule.section == "castPresentation" or rule.section == "plateStatus" then
        skin = side or "friendly"
    end
    if (key:match("LevelSize$") or key:match("LevelAnchor$")) and not P.Suite.Client.isForever
        and P.Suite.NameplateStyle.ClassicNativePlate(P.Get(ID, "nativeStyle")) then
        return false, Tr("Use a modern nameplate style to change the level number.")
    end
    if key:match("^aura.+IconSkin$") and not P.Suite.HostBridge.IconSkins() then
        return false, Tr("Requires MSUF Icon Skins.")
    end
    if not skin or ANY_LOOK[key] then return true end
    local activeScope = scope or Workspace.Kind()
    if not Skinned(key, activeScope) then
        return false, Tr(LOOK_REASON), P.Suite.NameplateKinds.Key(activeScope, "look"), "choice"
    end
    -- Target arrows can also show on friendly plates (their settings follow the enemy switch).
    local arrows = scope and key:sub(#scope + 1):find("^Target")
    if skin ~= true and not P.Get(ID, skin) and not arrows then
        return false, Tr("Turn on \"%s\" to change this."):format(Tr(SIDE_REASONS[skin])), skin, false
    end
    return true
end

-- Switches the tab: All nameplates (the plate type stays the one shown last) or a plate type. The selector, the
-- top bar, the name options of the type, the preview's sample and its All nameplates view follow it.
function Workspace.Select(ui, kind)
    local requested = kind
    local all, personal = kind == ALL, kind == PERSONAL
    if all or personal then kind = current end
    if not LABELS[kind] or ui.selecting then return false end
    ui.selecting = true
    local changed = current ~= kind
    current = kind
    for rows, scope in pairs(ui.nameOptionRows) do rows:SetShown(kind == scope) end
    -- The page builder lays out no flow sections: the editor is the page.
    P.Suite.HostBridge.SetMenuFlowEntries(ui.builder, {})
    changed = changed or tab ~= requested
    tab = requested
    -- An open overlay holds the rows of the plate type it opened on.
    if personal or changed then P.NameplatesOverlay.Close() end
    if ui.preview and ui.preview.personalPreviewEnabled and not personal then P.NameplatesPersonal.Leave(ui.preview) end
    if ui.selector then ui.selector:Refresh() end
    if changed and ui.copyPopup then ui.copyPopup.Hide() end
    local TopBar = P.NameplatesTopBar
    if TopBar then
        TopBar.RefreshTab(ui)
        TopBar.PaintDots(ui)
    end
    local side = SIDES[kind]
    if side and not personal then
        P.NameplatesAdvancedAuras.SelectSide(side, kind)
        -- Multi.Set paints the new view. Do not construct and paint the outgoing view first.
        P.ShowNameplatesSample(side, kind, ui.preview and ui.preview.groupPreviewEnabled ~= all)
    end
    if changed and not ui.building then
        local scroll = P.M.scrollFrame
        if scroll and scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
    end
    if ui.preview then
        P.NameplatesMultiPreview.Set(ui.preview, all)
        if personal then P.NameplatesPersonal.Enter(ui.preview) end
    end
    ui.selecting = nil
    return true
end

-- The preview left All nameplates on its own (a jump to a setting, a plate click): the plate type's tab shows.
function Workspace.LeftAll()
    local ui = Workspace.ui
    if tab ~= ALL or not ui or ui.selecting then return end
    tab = current
    if ui.selector then ui.selector:Refresh() end
    P.NameplatesTopBar.RefreshTab(ui)
end

-- The page's top bar (plan D7, Menu/EditorTopBar.lua): All nameplates and the plate type tabs, then Layout,
-- "Reset Enemy" and "Copy…" (NameplatesTopBar.lua).
-- Returns nil on a host without the selector or the builder's flow entries.
function Workspace.Header(ctx, builder)
    local values = { { value = ALL, text = Tr("All nameplates") } }
    for _, kind in ipairs(ORDER) do values[#values + 1] = { value = kind, text = Tr(LABELS[kind]) } end
    values[#values + 1] = { value = PERSONAL, text = Tr("Personal") }
    local ui = { nameOptionRows = {} }
    Workspace.ui = ui
    local TopBar = P.NameplatesTopBar
    local result = P.EditorTopBar.Header(ctx, builder, P.EditorShell.Module(ID), {
        ui = ui, values = values, title = "Nameplates",
        room = function() return TopBar and TopBar.Room() or 24 end,
        get = function() return Workspace.Tab() end, set = PickTab,
        meta = P.Meta(PAGE, ID, "view.area", "ephemeral"),
        actions = function(head, shell)
            if not (P.T.Button and TopBar) then return end
            TopBar.Build(ctx, head, shell)
            shell.copyPopup = AttachCopy(ctx, head, shell.copy)
        end })
    if not result then Workspace.ui = nil end
    return result
end

-- Restore an explicit selection once the editor exists.
function Workspace.Finish(ui, preview)
    if not ui then
        if preview and not preview._painted then preview:Paint() end
        return
    end
    if preview then
        preview.workspace, ui.preview = ui, preview
        P.EditorShell.FitViewport(preview, 320, ui, 2 * P.NameplatesPreviewLayout.PAGE_PAD)
        -- Maximize builds a second copy of the page and Restore shows the first again: the copy on screen is the one
        -- the tabs, the plate clicks and the preview callbacks drive, on the tab chosen last.
        preview.body:GetParent():HookScript("OnShow", function()
            P.NameplatesEditor.BindPreviewActions(preview)
            if Workspace.ui ~= ui then
                Workspace.ui = ui
                Workspace.Select(ui, Workspace.Tab())
            end
        end)
    end
    Workspace.Select(ui, Workspace.Tab())
    if preview and not preview._painted then preview:Paint() end
    ui.building = nil
end
