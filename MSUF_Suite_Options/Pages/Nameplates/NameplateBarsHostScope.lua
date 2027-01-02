local _, P = ...
-- The 7.0 core has no preset hook yet; remove this file and its TOC line when 7.0 ships RegisterSlantedPresetTarget.
-- The Bars scope of a host that lacks that hook. MSUF's "Apply slanted bars to all frames" reaches nameplates only
-- through the Slanted provider of a registered Bars scope, and that scope puts a Nameplates entry in the scope list,
-- a Nameplates switch in the Slanted and Rounded sections and a nameplate sample in their cards. Every nameplate bar
-- setting is in the Nameplates editor; the scope builds one note and its button, and keeps the page Reset
-- (NameplateBarTextures.lua resets). A host with the hook registers nothing here (Textures.Register).
local Bridge, Kinds = P.Suite.HostBridge, P.Suite.NameplateKinds
local Textures = P.NameplateBarTextures
local ID = "nameplates"
local Scope = {}
P.NameplateBarsHostScope = Scope
local specs = Textures.Specs
local health, rounded, slanted = specs.health, specs.rounded, specs.slanted
local NOTE_SECTION, REMOVED = Textures.NOTE_SECTION, Textures.REMOVED
local OWN_SLANTED_SECTION = slanted.section

-- The enemy plate type's view of the settings: the shape samples of MSUF's Bars page follow it.
local function SampleView()
    Kinds.Resolve(P.S.Config(ID))
    return Kinds.Views.enemy
end

local function ShapePreview(card, width, height, settings)
    local Style = P.Suite.NameplateStyle
    local host = CreateFrame("Frame", nil, card)
    host:SetPoint("TOPLEFT", card, "TOPLEFT", 20, -36)
    host:SetSize(width, height)
    local function Bar(y, size, value, r, g, b)
        local bar = CreateFrame("StatusBar", nil, host)
        bar:SetPoint("TOPLEFT", host, "TOPLEFT", 0, y)
        bar:SetSize(width, size)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(r, g, b)
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(value)
        local background = bar:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints(bar)
        background:SetColorTexture(.11, .11, .11, 1)
        return bar, background, Style.CreateBorder(bar)
    end
    local healthBar, healthBack, healthBorder = Bar(0, height - 10, 78, .72, .24, .18)
    local power, powerBack, powerBorder = Bar(10 - height, 10, 66, .25, .48, .81)
    function host:Refresh()
        local enabled, material, shapedPower = settings(SampleView())
        Style.SetShapeSample(healthBar, healthBorder, enabled, healthBar:GetStatusBarTexture(), nil, material, healthBack)
        Style.SetShapeSample(power, powerBorder, enabled and shapedPower, power:GetStatusBarTexture(), nil, material, powerBack)
        Style.PaintBorder(healthBorder, healthBar, 1, "000000")
        Style.PaintBorder(powerBorder, power, 1, "000000")
    end
    return host
end

local function ShapeProvider(legacy, section, settings)
    local keys = Textures.Expand({ legacy })
    return {
        enabledMeta = P.Meta("opt_bars", ID, keys[1], "setting", section),
        getEnabled = function() return Textures.AllOn(keys) end,
        setEnabled = function(value) return Textures.EveryType(keys, value) end,
        preview = function(card, width, height) return ShapePreview(card, width, height, settings) end,
    }
end

local function SlantedProvider()
    local Style = P.Suite.NameplateStyle
    local provider = ShapeProvider("enemySlantedHealth", "bars_slanted", Style.SlantedSettings)
    local directions = Textures.Expand({ "slantedDirection" })
    provider.getDirection = function() return Style.SlantedDirections[P.Get(ID, directions[1])] or "DEFAULT" end
    provider.setDirection = function(value)
        for index, direction in ipairs(Style.SlantedDirections) do
            if direction == value then return Textures.EveryType(directions, index) end
        end
        return false
    end
    return provider
end

-- The scope builds the note only. Saved values, the page Reset, the Rounded and Slanted switches in the shared
-- host sections and the search targets stay as they were.
local function BarsProvider()
    return {
        build = function(ctx, builder)
            P.M.TrackRefresh(ctx, P.ForgetAvailability)
            Textures.NoteSection(ctx, builder, health.page, NOTE_SECTION,
                P.Tr("Nameplate bars are now set on the Nameplates page, next to the preview."), "health")
        end,
        canReset = function() return P.Available(ID) end,
        prepare = function() return not P.Combat() end,
        reset = function()
            if P.Combat() then return false end
            local values = Textures.BarDefaults()
            local defaults = P.Suite.Presets.PageDefaults()[ID]
            for key in pairs(values) do
                if defaults[key] ~= nil then values[key] = defaults[key] end
            end
            return P.S.ResetKeys(ID, values)
        end,
        finish = P.Refresh,
        warning = function() return P.Tr("Reset %s to defaults?"):format(P.Tr("Nameplates")) end,
    }
end

-- The setting key of a search target: the shape's first stored key, or the name it had before the split.
local function IsTarget(spec, key)
    local prefix = "msufsuite.nameplates."
    return key == prefix .. Textures.SectionKeys(spec)[1] or key == prefix .. spec.legacy[1]
end

-- Old targets (saved searches, favourites, links) of a section the scope no longer builds land on the note and its
-- button; the shared Rounded and Slanted sections still open themselves.
local function ResolveBars(provider, page, target)
    local section = page == health.page and target and target.sectionId
    if not section then return end
    local key = target.settingKey
    if provider.slanted and section == slanted.section and IsTarget(slanted, key)
        or provider.rounded and section == rounded.section and IsTarget(rounded, key) then
        Bridge.SelectBarsExtension(P.M, "suite_nameplates")
    end
    if section == rounded.section or provider.slanted and section == slanted.section then
        return page, target, { accordion = { [page .. ":" .. section] = true } }
    end
    if REMOVED[section] or not provider.slanted and section == slanted.section then
        local note = P.Meta(page, ID, "action.editInNameplates", "action", NOTE_SECTION)
        note.pageKey = page
        return page, note, { accordion = { [page .. ":" .. NOTE_SECTION] = true } }
    end
end

-- Returns whether the host took the scope. The shared sections that carry a Nameplates switch are the host's.
function Scope.Register()
    for _, spec in pairs(specs) do spec.registered = nil end
    slanted.section = OWN_SLANTED_SECTION
    local provider = BarsProvider()
    if Bridge.HasSharedSlantedBars(P.M) then provider.slanted = SlantedProvider() end
    if Bridge.HasSharedRoundedBars(P.M) then
        provider.rounded = ShapeProvider("roundedHealth", rounded.section, P.Suite.NameplateStyle.RoundedSettings)
    end
    health.registered = Bridge.RegisterBarsScope(P.M, "suite_nameplates", P.Tr("Nameplates"), provider)
    if not health.registered then return false end
    if provider.slanted then slanted.section = "bars_slanted" end
    rounded.registered, slanted.registered = provider.rounded ~= nil, provider.slanted ~= nil
    specs.outline.registered, specs.highlight.registered, specs.absorb.registered = true, true, true
    Bridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.NameplateHealthTextures", function(page, target)
        return ResolveBars(provider, page, target)
    end)
    return true
end
