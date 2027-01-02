-- The Nameplates preview shows and stores what the game draws. Runs the page in MSUF 8.0's menu on both clients; anchors
-- resolve to places as in the client.
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local ID = "nameplates"

local RATIO = { LEFT = { 0, .5 }, RIGHT = { 1, .5 }, TOP = { .5, 1 }, BOTTOM = { .5, 0 }, CENTER = { .5, .5 },
    TOPLEFT = { 0, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { 0, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- The low and high edge of a region on one axis (1 = x, 2 = y), in screen pixels.
local function Edges(region, axis)
    local scale = region:GetEffectiveScale()
    local size = ((axis == 1 and region.width or axis == 2 and region.height) or 0) * scale
    local low, high, start
    for index = 1, region:GetNumPoints() do
        local point, relative, relativePoint, x, y = region:GetPoint(index)
        local a, b = Edges(relative or region:GetParent(), axis)
        local target = a + (b - a) * RATIO[relativePoint or point][axis] + ((axis == 1 and x or axis == 2 and y) or 0) * scale
        local ratio = RATIO[point][axis]
        if ratio == 0 then low = target elseif ratio == 1 then high = target end
        start = start or target - size * ratio
    end
    if low and high then return low, high end
    start = start or 0
    return start, start + size
end

local function InstallWidgets(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetTextHeight", "SetPointsOffset", "ClearTextureSlice",
        "AddMaskTexture", "RemoveMaskTexture", "SetVertexOffset", "SetGradient" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
    function methods:CreateMaskTexture() return self:CreateTexture() end
    function methods:GetUnboundedStringWidth() return self:GetStringWidth() end
    function methods:IsVisible()
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    function methods:GetCenter()
        local left, right = Edges(self, 1)
        local bottom, top = Edges(self, 2)
        local scale = self:GetEffectiveScale()
        return (left + right) / 2 / scale, (bottom + top) / 2 / scale
    end
end

local function OpenPage(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallWidgets })
    local env, input = mw.env, { x = 400, y = 300 }
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsAltKeyDown = function() return false end, function() return false end
    env.IsShiftKeyDown = function() return false end
    env.GetCursorPosition = function() return input.x, input.y end
    env.IsMouseButtonDown = function() return input.pressed == true end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.AbbreviateLargeNumbers = function(value) return math.floor(value / 1000) .. "K" end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.C_CVar.GetCVar = function() return "1" end
    env.GetCVarNumberOrDefault = function() return 0 end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = mw.world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    Load("MSUF_Suite", {})
    local P = {}
    assert(env.MSUFSuite.Database.Initialize(nil))
    env.MSUFSuite.Suite.Config(ID).enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    P.PreviewSnap.SetEnabled(false) -- a snap would round the way to another part's edge
    assert(mw.M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    local page = { mw = mw, P = P, env = env, input = input, flavor = flavor }
    -- Writes the settings, opens the plate type and returns its editor and sample.
    function page.Show(scope, values)
        if values then assert(P.SetMany(ID, values)) end
        assert(P.NameplatesWorkspace.Open(scope))
        mw:RunTimers(1000)
        local ui = P.NameplatesWorkspace.ui.preview
        ui:Paint()
        return ui, assert(ui.samplesByPrefix[ui.sampleKind])
    end
    return page
end

local function Near(value, want, message)
    assert(math.abs(value - want) < .01, ("%s: %.2f instead of %.2f"):format(message, value, want))
end

-- Blizzard scales each aura icon, never the list it sits in (NamePlateAurasMixin:RefreshList). So the icon size changes the
-- icons alone: a row keeps its distance to the plate, and its stored offset counts in plate units. Only the one control icon
-- of a player scales with its frame (NamePlateAurasMixin:RefreshLossOfControl).
local ROWS = { { "auras", "Auras" }, { "buffs", "Buffs" }, { "control", "ControlAura" } }
local function CheckAuraRows(page)
    local P, input = page.P, page.input
    local function Icon(s, row)
        local cell, slot = s.cell:GetEffectiveScale(), s[row].icons[1].edge
        local left, right = Edges(slot, 1)
        local bottom, top = Edges(slot, 2)
        return left / cell, bottom / cell, (right - left) / cell, top / cell
    end
    for _, percent in ipairs({ 100, 140, 70 }) do
        local size = percent / 100
        local values = { enemyLook = 4, enemy = true, auraScaleMode = 2, auraScalePercent = percent, enemyNpcAuraMode = 2, enemyNpcDebuffs = true }
        for _, row in ipairs(ROWS) do values["enemy" .. row[2] .. "OffsetX"], values["enemy" .. row[2] .. "OffsetY"] = 0, 0 end
        local ui, s = page.Show("enemy", values)
        local title = ("%s, aura icon size %d%%, "):format(page.flavor, percent)
        local before = {}
        for _, row in ipairs(ROWS) do before[row[1]] = { Icon(s, row[1]) } end
        local _, nameTop = Edges(s.name, 2)
        Near(before.auras[2], nameTop / s.cell:GetEffectiveScale(), title .. "the debuffs do not sit on the name")
        Near(before.auras[3], 22 * size, title .. "the debuff icon has the wrong size")
        Near((select(2, Edges(s.auras, 1)) - Edges(s.auras, 1)) / s.cell:GetEffectiveScale(), 70 * size, title .. "the row's handle does not frame its icons")
        local barLow, barHigh = Edges(s.bar, 2)
        Near((before.control[2] + before.control[4]) / 2, (barLow + barHigh) / 2 / s.cell:GetEffectiveScale(), title .. "the control icon left the bar's middle")
        for _, row in ipairs(ROWS) do values["enemy" .. row[2] .. "OffsetX"], values["enemy" .. row[2] .. "OffsetY"] = 40, 30 end
        for _, player in ipairs({ false, true }) do
            ui, s = page.Show("enemy", values)
            ui.enemyPlayer = player
            ui:Paint()
            for _, row in ipairs(ROWS) do
                local x, y = Icon(s, row[1])
                if not player then
                    Near(x - before[row[1]][1], 40, title .. row[2] .. " stored 40 to the right moved")
                    Near(y - before[row[1]][2], 30, title .. row[2] .. " stored 30 up moved")
                elseif row[1] == "control" then
                    Near(s.control:GetScale(), size, title .. "a player's control icon does not scale with its frame")
                end
            end
        end
        ui.enemyPlayer = false
        ui, s = page.Show("enemy", { enemyAurasOffsetX = 0, enemyAurasOffsetY = 0, auraEnemyDebuffAnchor = 4,
            auraEnemyDebuffGrowth = 2, auraEnemyDebuffPerRow = 2, auraEnemyDebuffGap = 3,
            auraEnemyControlAnchor = 8, auraEnemyControlGrowth = 3, auraEnemyControlPerRow = 1, auraEnemyControlGap = 5,
            auraEnemyBuffAnchor = 2, auraEnemyBuffGrowth = 1, enemyBuffsOffsetX = 0, enemyBuffsOffsetY = 0,
            enemyControlAuraOffsetX = 0, enemyControlAuraOffsetY = 0 })
        local slots, scale = s.auras.icons, s.cell:GetEffectiveScale()
        local right = select(2, Edges(s.bar, 1))
        Near(select(2, Edges(slots[1].edge, 1)), right, title .. "the first debuff missed the right edge")
        Near((Edges(slots[1].edge, 1) - Edges(slots[2].edge, 1)) / scale, 27 * size, title .. "growth and spacing")
        Near((Edges(slots[3].edge, 2) - Edges(slots[1].edge, 2)) / scale, 27 * size, title .. "second line")
        Near(Edges(s.buffs.icons[1].edge, 1), Edges(s.bar, 1), title .. "the first buff missed the left edge")
        Near((Edges(s.control.icons[1].edge, 2) - Edges(s.control.icons[2].edge, 2)) / scale, 29 * size, title .. "control wrap")
        assert(s.control.icons[2].edge:IsShown(), "missing second NPC control icon")
        ui.enemyPlayer = true
        ui:Paint()
        assert(not s.control.icons[2].edge:IsShown(), "player sample displayed two control icons")
        assert(P.SetMany(ID, { auraEnemyControlAnchor = 1, auraEnemyControlGrowth = 1, auraEnemyControlPerRow = 0, auraEnemyControlGap = 0 }))
        ui:Paint()
        ui.enemyPlayer = false
        ui:Paint()
        Near((Edges(s.control.icons[2].edge, 1) - Edges(s.control.icons[1].edge, 1)) / scale, 24 * size, title .. "hidden control reset")
        ui, s = page.Show("enemy", { auraEnemyDebuffAnchor = 1, auraEnemyDebuffGrowth = 1, auraEnemyDebuffPerRow = 0, auraEnemyDebuffGap = 0,
            auraEnemyBuffAnchor = 1, auraEnemyBuffGrowth = 2 })
        assert(s.auras:IsVisible(), title .. "the debuff row is hidden")
        local cell = s.cell:GetEffectiveScale()
        local function Run(script)
            local handler = s.auras:GetScript(script)
            if handler then handler(s.auras, "LeftButton") end
        end
        input.pressed = true
        Run("OnMouseDown")
        for part = 1, 2 do
            input.x, input.y = 400 + 20 * part * cell, 300 + 15 * part * cell
            Run("OnUpdate")
        end
        input.pressed = false
        Run("OnMouseUp")
        Run("OnClick")
        input.x, input.y = 400, 300
        page.mw:RunTimers(100)
        assert(P.Get(ID, "enemyAurasOffsetX") == 40 and P.Get(ID, "enemyAurasOffsetY") == 30,
            ("%sa drag of the debuffs by 40, 30 stored %s, %s"):format(title, tostring(P.Get(ID, "enemyAurasOffsetX")),
                tostring(P.Get(ID, "enemyAurasOffsetY"))))
    end
end

-- Without a role color of the Suite the client paints the bar (CompactUnitFrame_UpdateHealthColor): a player in the class
-- color while class colors are on, a neutral NPC yellow, an enemy red, a friend green.
local HOSTILE, NEUTRAL, FRIENDLY = "c64b52", "ffff00", "52a873"
local function CheckNativeColors(page)
    local P, class = page.P, page.env.RAID_CLASS_COLORS.WARRIOR
    local classHex = ("%02x%02x%02x"):format(math.floor(class.r * 255 + .5), math.floor(class.g * 255 + .5), math.floor(class.b * 255 + .5))
    local function Is(title, value, want)
        assert(value == want, ("%s, %s: %s instead of %s"):format(page.flavor, title, tostring(value), want))
    end
    for _, look in ipairs({ 4, 2 }) do -- the Suite's look and Blizzard's
        local base = { enemyRoleColors = false, neutralRoleColors = false, friendlyNamesOnly = 4, friendlyNPCs = 2 }
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do base[scope .. "Look"] = look end
        for _, colors in ipairs({ { 2, "1", classHex, classHex }, { 3, "1", HOSTILE, FRIENDLY }, { 1, "1", classHex, classHex }, { 1, "0", HOSTILE, FRIENDLY } }) do
            base.classColors = colors[1]
            page.env.C_CVar.GetCVar = function(key) return key:find("ClassColor") and colors[2] or "1" end
            local title = ("look %d, class colors %d/%s"):format(look, colors[1], colors[2])
            local ui, s = page.Show("enemy", base)
            Is(title .. ", enemy", s.healthFillColor, HOSTILE)
            ui.enemyPlayer = true
            ui:Paint()
            Is(title .. ", enemy player", s.healthFillColor, colors[3])
            ui.enemyPlayer = false
            Is(title .. ", neutral", select(2, page.Show("neutral")).healthFillColor, NEUTRAL)
            Is(title .. ", friendly player", select(2, page.Show("friendly")).healthFillColor, colors[4])
            Is(title .. ", friendly NPC", select(2, page.Show("friendlyNpc")).healthFillColor, FRIENDLY)
        end
    end
    page.env.C_CVar.GetCVar = function() return "1" end
    -- All nameplates: the same plates side by side.
    P.NameplatesWorkspace.Open("all")
    page.mw:RunTimers(1000)
    local ui = P.NameplatesWorkspace.ui.preview
    ui:Paint()
    for index, record in ipairs(ui.groupPreview.samples) do
        if P.NameplatesMultiPreview.SAMPLES[index].scope == "neutral" then Is("All nameplates, neutral", record.sample.healthFillColor, NEUTRAL) end
    end
    -- A name-only plate shows the same color as its hidden bar.
    local _, s = page.Show("neutral", { neutralLook = 3, neutralPlateNameOnly = true, neutralNameOnlyMode = 1, neutralPlateNameTypeColor = false })
    local r, g, b = s.nameText:GetTextColor()
    Is("neutral name only", ("%g %g %g"):format(r, g, b), "1 1 0")
    page.Show("neutral", { neutralPlateNameOnly = false })
end

-- The role samples take the colors of HealthAppearance.RoleFillColor and the conditions of Roles.Get: separate quest colors
-- follow the plate type, a mob held by another tank has a color only in tank mode.
local function CheckRoleColors(page)
    local P, Roles = page.P, page.env.MSUFSuite.NameplateStyle.Roles
    local function Is(title, value, want)
        assert(value == want, ("%s, %s: %s instead of %s"):format(page.flavor, title, tostring(value), want))
    end
    for scope, split in pairs({ enemy = "0000ff", neutral = "00ff00" }) do
        local function Set(values)
            local own = {}
            for key, value in pairs(values) do own[scope .. key] = value end
            return page.Show(scope, own)
        end
        Set({ Look = 4, RoleColors = true, ColorsOutside = true, ColorsInDungeons = true, QuestColors = true, QuestEnabled = true,
            QuestColor = "111111", QuestNeutralColor = "00ff00", QuestHostileColor = "0000ff" })
        for _, separate in ipairs({ false, true }) do
            local ui, s = Set({ QuestReactionColors = separate })
            ui.questSample = true
            ui:Paint()
            Is(scope .. " quest sample, separate colors " .. tostring(separate), s.healthFillColor, separate and split or "111111")
            Is(scope .. " quest color of a name", P.Suite.HostBridge.NameplateRoleHex(P.S.Config(ID), "Quest", scope), separate and split or "111111")
            ui.questSample = false
        end
    end
    local held
    for index, role in ipairs(Roles) do if role.key == "OtherTank" then held = index end end
    for _, tank in ipairs({ true, false }) do
        local ui, s = page.Show("enemy", { enemyTankMode = tank, enemyOtherTankEnabled = true, enemyOtherTankColor = "123456" })
        ui.previewRole, ui.previewRoleSource = held, P.Get(ID, "enemyPreviewRole")
        ui:Paint()
        Is("held by another tank, tank mode " .. tostring(tank), s.healthFillColor, tank and "123456" or HOSTILE)
        ui.previewRole = nil
    end
end

-- Blizzard shows its elite / rare icon on enemy-side plates only (NamePlateFriendlyFrameOptions.showClassificationIndicator is
-- false): a friendly NPC has neither the part nor the icon. The offsets old profiles hold stay stored.
local function CheckEliteIcon(page)
    local P = page.P
    local R, Elements = P.NameplatesRegistry, P.NameplatesElements
    page.env.C_CVar.GetCVar = function(key) return key == "nameplateInfoDisplay" and "\1" .. string.char(64 + 5) or "1" end
    assert(P.SetMany(ID, { friendlyNpcClassificationOffsetX = 7, friendlyNPCs = 2 }))
    for scope, draws in pairs({ enemy = true, neutral = true, friendly = false, friendlyNpc = false }) do
        local ui, s = page.Show(scope, { [scope .. "Look"] = 4 })
        local title = page.flavor .. " " .. scope .. ": "
        local listed = false
        for _, part in ipairs(R.PartsFor(scope)) do listed = listed or part.key == "classification" end
        assert(listed == draws, title .. "the parts list has the wrong answer for Blizzard's elite icon")
        assert(Elements.Applies(ui, Elements.BY_KEY.classification) == draws, title .. "the element list has the wrong answer")
        ui.raidMarked, ui.showAll = false, true
        ui:Paint()
        assert(s.classification:IsShown() == draws, title .. "the sample with every part has the wrong elite icon")
        ui.showAll = false
        ui:Paint()
        assert(draws or not s.classification:IsShown(), title .. "the ordinary sample draws an elite icon the game never shows")
        ui.raidMarked = nil
    end
    assert(P.Get(ID, "friendlyNpcClassificationOffsetX") == 7 and R.Dropped("friendlyNpcClassificationOffsetX"),
        "the stored offset was lost or has no reason")
    page.env.C_CVar.GetCVar = function() return "1" end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local page = OpenPage(flavor)
    CheckAuraRows(page)
    CheckNativeColors(page)
    CheckRoleColors(page)
    CheckEliteIcon(page)
end
print("Suite nameplates preview: aura rows, colors and the elite icon as in the game on both clients")
