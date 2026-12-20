-- Clean-room Retail Professions Book (Blizzard_ProfessionsBook) skin contract.
-- Verifies parentKey frame resolution (no legacy globals), readability over
-- dark surfaces, icon/bar/card/help-button skinning, secure SpellButton
-- handling without writing Blizzard frames, dynamic Blizzard update hooks,
-- live theme/appearance refreshes, combat deferral and full restoration.
local root = assert(arg[1], "Suite root required")
local skin = root .. "/MSUF_Suite_Skin/"
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local function Near(a, b, eps)
    return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 0.01)
end

local function ColorIs(rgba, expected)
    return rgba and Near(rgba[1], expected[1]) and Near(rgba[2], expected[2])
        and Near(rgba[3], expected[3])
end

local locked = false
function InCombatLockdown() return locked end
function securecallfunction(fn, ...) return fn(...) end
function hooksecurefunc(target, method, callback)
    if type(target) == "string" then target, method, callback = _G, target, method end
    local original = target[method]
    target[method] = function(...)
        local r1, r2 = original(...)
        callback(...)
        return r1, r2
    end
end
EventUtil = { ContinueOnAddOnLoaded = function() end }
EventRegistry = { RegisterCallback = function() end, UnregisterCallback = function() end }

local createdFrames = {}
local frameState = setmetatable({}, { __mode = "k" })

local function MakeWidget(kind, name, parent, implicit, explicit)
    local internal = {
        kind = kind,
        name = name,
        parent = parent,
        shown = true,
        alpha = 1,
        rgba = { 1, 1, 1, 1 },
        shadow = { 0, 0, 0, 0, 0, 0 },
        texCoords = { 0, 1, 0, 1 },
        blendMode = "BLEND",
        desaturated = false,
        texture = nil,
        points = {},
        regions = {},
        children = {},
        frameLevel = parent and ((frameState[parent].frameLevel or 1) + 1) or 1,
        mouseEnabled = true,
        implicit = implicit == true,
        explicit = explicit == true,
        lockedFields = false,
        createdTextures = 0,
    }
    local obj = {}
    frameState[obj] = internal
    if name then _G[name] = obj end
    if parent then
        local p = frameState[parent]
        if kind == "Texture" or kind == "FontString" then
            p.regions[#p.regions + 1] = obj
        else
            p.children[#p.children + 1] = obj
        end
    end

    function obj:GetObjectType() return internal.kind end
    function obj:GetName() return internal.name end
    function obj:GetParent() return internal.parent end
    function obj:SetParent(p)
        if internal.parent then
            local old = frameState[internal.parent].children
            for index = #old, 1, -1 do
                if old[index] == obj then table.remove(old, index) end
            end
        end
        internal.parent = p
        if p then
            local list = frameState[p].children
            list[#list + 1] = obj
        end
    end
    function obj:IsForbidden() return false end
    function obj:IsProtected() return internal.implicit or internal.explicit, internal.explicit end
    function obj:IsShown() return internal.shown end
    function obj:IsVisible()
        return internal.shown and (not internal.parent or internal.parent:IsVisible())
    end
    function obj:Show() internal.shown = true end
    function obj:Hide() internal.shown = false end
    function obj:SetShown(v) internal.shown = v == true end
    function obj:GetAlpha() return internal.alpha end
    function obj:SetAlpha(v) internal.alpha = v; internal.rgba[4] = v end
    function obj:GetVertexColor() return unpack(internal.rgba) end
    function obj:SetVertexColor(r, g, b, a)
        internal.rgba = { r, g, b, a or 1 }
        internal.alpha = a or 1
    end
    function obj:SetColorTexture(r, g, b, a)
        internal.colorTexture = { r, g, b, a or 1 }
        internal.rgba = { r, g, b, a or 1 }
    end
    function obj:GetTextColor() return unpack(internal.rgba) end
    function obj:SetTextColor(r, g, b, a) internal.rgba = { r, g, b, a or 1 } end
    function obj:GetShadowOffset() return internal.shadow[1], internal.shadow[2] end
    function obj:SetShadowOffset(x, y) internal.shadow[1], internal.shadow[2] = x, y end
    function obj:GetShadowColor()
        return internal.shadow[3], internal.shadow[4], internal.shadow[5], internal.shadow[6]
    end
    function obj:SetShadowColor(r, g, b, a)
        internal.shadow[3], internal.shadow[4], internal.shadow[5], internal.shadow[6] = r, g, b, a
    end
    function obj:SetText(text) internal.text = text end
    function obj:GetText() return internal.text end
    function obj:SetTexture(tex) internal.texture = tex end
    function obj:GetTexture() return internal.texture end
    function obj:GetTextureFilePath() return internal.texture end
    function obj:GetBlendMode() return internal.blendMode end
    function obj:SetBlendMode(mode) internal.blendMode = mode end
    function obj:IsDesaturated() return internal.desaturated end
    function obj:SetDesaturated(flag) internal.desaturated = flag == true end
    function obj:GetTexCoord()
        local c = internal.texCoords
        if #c == 8 then return c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8] end
        return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
    end
    function obj:SetTexCoord(...) internal.texCoords = { ... } end
    function obj:ClearAllPoints() internal.points = {} end
    function obj:SetPoint(...)
        local point = { ... }
        for index = 1, #internal.points do
            if internal.points[index][1] == point[1] then
                internal.points[index] = point
                return
            end
        end
        internal.points[#internal.points + 1] = point
    end
    function obj:GetNumPoints() return #internal.points end
    function obj:GetPoint(index) return unpack(internal.points[index] or {}) end
    function obj:SetWidth(w) internal.width = w end
    function obj:SetHeight(h) internal.height = h end
    function obj:SetSize(w, h) internal.width, internal.height = w, h end
    function obj:GetFrameLevel() return internal.frameLevel end
    function obj:SetFrameLevel(level) internal.frameLevel = level end
    function obj:EnableMouse(flag) internal.mouseEnabled = flag == true end
    function obj:GetRegions() return unpack(internal.regions) end
    function obj:GetChildren() return unpack(internal.children) end
    function obj:GetHighlightTexture() return internal.highlightTexture end
    function obj:SetHighlightTexture(tex) internal.highlightTexture = tex end
    function obj:GetPushedTexture() return internal.pushedTexture end
    function obj:SetPushedTexture(tex) internal.pushedTexture = tex end
    function obj:GetDisabledTexture() return internal.disabledTexture end
    function obj:SetDisabledTexture(tex) internal.disabledTexture = tex end
    function obj:GetNormalTexture()
        internal.normalReads = (internal.normalReads or 0) + 1
        return internal.normalTexture
    end
    function obj:CreateTexture(_, layer, _, sublevel)
        assert(not internal.explicit, "created texture on explicitly protected Blizzard button")
        internal.createdTextures = internal.createdTextures + 1
        local tex = MakeWidget("Texture", nil, obj)
        frameState[tex].layer, frameState[tex].sublevel = layer, sublevel
        return tex
    end
    function obj:CreateFontString(_, layer)
        assert(not internal.explicit, "created fontstring on explicitly protected Blizzard button")
        local fs = MakeWidget("FontString", nil, obj)
        frameState[fs].layer = layer
        return fs
    end
    return obj
end

local function FreezeBlizzardFields(widget)
    local state = frameState[widget]
    state.lockedFields = true
    setmetatable(widget, {
        __newindex = function(_, key, value)
            -- hooksecurefunc replaces method functions on frames; reject all
            -- arbitrary field writes so Blizzard frames stay untainted.
            if type(value) == "function" and type(rawget(widget, key)) == "function" then
                rawset(widget, key, value)
                return
            end
            error("wrote addon field '" .. tostring(key) .. "' onto Blizzard frame")
        end,
    })
end

function CreateFrame(kind, name, parent)
    local frame = MakeWidget(kind or "Frame", name, parent)
    createdFrames[#createdFrames + 1] = frame
    return frame
end

-- Minimal real MSUF_Suite_Skin environment loading the actual modules in TOC order.
local palette = {
    title = { 0.96, 0.97, 1.00, 1 },
    text = { 0.92, 0.95, 1.00, 1 },
    muted = { 0.66, 0.71, 0.78, 0.96 },
    accentAlt = { 0.85, 0.64, 0.26, 1 },
    accentBright = { 0.36, 0.61, 1.00, 1 },
    borderSoft = { 0.14, 0.15, 0.18, 0.76 },
    iconBorder = { 0.20, 0.22, 0.25, 0.92 },
    hover = { 0.30, 0.40, 0.55, 0.50 },
    pressed = { 0.12, 0.25, 0.45, 1.00 },
    ink = { 0.03, 0.04, 0.05, 0.96 },
    disabled = { 0.46, 0.51, 0.59, 0.82 },
}

local surfaces = setmetatable({}, { __mode = "k" })
local queuedJobs, deferredCombat = {}, {}
local function FlushJobs()
    local index = 1
    while queuedJobs[index] do
        queuedJobs[index]()
        index = index + 1
    end
    queuedJobs = {}
end

local NS = {
    path = "Interface\\AddOns\\MSUF_Suite_Skin\\",
    Client = {
        isForever = false,
        isMainline = true,
        hasSecrets = false,
        IsAddOnLoaded = function(addon) return addon == "Blizzard_ProfessionsBook" end,
    },
    IsCombatLocked = function() return locked end,
    Public = function() return true end,
    Defaults = {
        theme = {
            iconBorderStyle = "theme",
            iconBorderThickness = 1,
            iconBorderPadding = 0,
            iconBorderOpacity = 1,
            flatBlizzardButtons = true,
        },
    },
    DB = {
        enabled = true,
        theme = {
            iconBorderStyle = "theme",
            iconBorderThickness = 1,
            iconBorderPadding = 0,
            iconBorderOpacity = 1,
            flatBlizzardButtons = true,
        },
    },
    Theme = {
        GetColor = function(key)
            local c = palette[key] or palette.text
            return c[1], c[2], c[3], c[4]
        end,
    },
    CombatGate = {
        RunOrDefer = function(key, cb)
            if not locked then cb(); return true end
            deferredCombat[key] = cb
            return false, "combat"
        end,
        Cancel = function(key) deferredCombat[key] = nil end,
    },
    ContentMotion = {
        Watch = function(frame)
            return not (frame and frameState[frame] and frameState[frame].implicit)
        end,
    },
    BlizzardYellow = {
        TrackFrame = function() end,
        TrackDropdown = function() end,
    },
    WindowActionSkin = {
        GetExplicitKind = function() return false end,
        HasOwnedStates = function() return false end,
        IsApplied = function() return false end,
        Restore = function() end,
        DisableOwner = function() end,
    },
    WindowControls = { Attach = function() end },
    GenericWindows = {
        IsCategoryEnabled = function() return true end,
        ApplyFrame = function(root, owner, mode)
            surfaces[root] = { target = root, spec = mode, visible = true, owner = owner }
            return true, "applied"
        end,
    },
}

local function MakeSurfaceRecord(target, spec, kind)
    local rec = surfaces[target]
    if not rec then
        rec = {
            target = target,
            kind = kind or "panel",
            fill = MakeWidget("Texture", nil, target),
            edge = MakeWidget("Texture", nil, target),
            highlight = MakeWidget("Texture", nil, target),
            pushed = MakeWidget("Texture", nil, target),
            disabled = MakeWidget("Texture", nil, target),
        }
        surfaces[target] = rec
    end
    rec.spec = spec
    rec.kind = kind or rec.kind
    rec.visible = true
    return rec
end

NS.Surface = {
    Attach = function(target, spec) return MakeSurfaceRecord(target, spec, "panel") end,
    Ensure = function(target, spec) return MakeSurfaceRecord(target, spec, "panel") end,
    SkinOwnedButton = function(target, spec, active)
        local rec = MakeSurfaceRecord(target, spec, "button")
        rec.active = active == true
        return rec
    end,
    EnsureOwnedButtonHighlightLayer = function() end,
    RepairOwnedTabLayers = function() end,
    SetVisible = function(target, visible)
        if surfaces[target] then surfaces[target].visible = visible == true end
    end,
    SetActive = function(target, active)
        if surfaces[target] then surfaces[target].active = active == true end
    end,
    SetNativeStateSync = function() end,
    IsWarm = function() return false end,
}

C_Timer = { After = function(_, fn) queuedJobs[#queuedJobs + 1] = fn end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
ButtonGroupBaseMixin = { Event = { Selected = "Selected" } }
DropdownButtonMixin = { Event = { OnMenuOpen = "OnMenuOpen", OnMenuClose = "OnMenuClose" } }

local function Load(rel)
    assert(loadfile(skin .. rel))("MSUF_Suite_Skin", NS)
end

Load("../tools/fixtures/appearance_safety.lua")
Load("../MSUF_Suite/Appearance/Cosmetics.lua")
Load("Core/Registry.lua")
NS.Registry.GetSurface = function(target) return surfaces[target] end
Load("Core/Checkmarks.lua")
Load("Core/CheckmarksMenus.lua")
Load("Rendering/IconSkin.lua")
Load("Rendering/ControlSkin.lua")
Load("Adapters/AdapterKit.lua")
Load("Adapters/AdapterTextColors.lua")
Load("Adapters/MajorWindows.lua")
Load("Adapters/MajorWindowsProfessions.lua")
Load("Adapters/MajorWindowsItems.lua")

Check(NS.MajorWindowsShared == nil, "NS.MajorWindowsShared was not cleared after TOC load order")

-- Native action inference and texture tracking share one current observation.
do
    local button = MakeWidget("Button", "ProfessionArtProbe")
    local state = frameState[button]
    Check(NS.ControlSkin.ApplyButton(button, "art-probe", {}), "native button was refused")
    Check(state.normalReads == 1, "control re-read the normal texture to resolve an action")
    state.normalReads = 0
    Check(NS.ControlSkin.ApplyButton(button, "art-probe", {}), "recycled native button was refused")
    Check(state.normalReads == 1, "recycled control lost its single live observation")
    NS.ControlSkin.DisableOwner("art-probe")
end

-- Build a faithful Retail Blizzard_ProfessionsBook hierarchy (parentKey-only,
-- matching Mainline/Blizzard_ProfessionsBookTemplates.xml).
local function MakeSpellButton(parent, id, shown, isPassive)
    local btn = MakeWidget("CheckButton", nil, parent, false, true)
    btn.IconTexture = MakeWidget("Texture", nil, btn)
    btn.highlightTexture = MakeWidget("Texture", nil, btn)
    btn.spellString = MakeWidget("FontString", nil, btn)
    btn.subSpellString = MakeWidget("FontString", nil, btn)
    btn.isPassive = isPassive == true
    btn.spellString:SetTextColor(isPassive and 0.32 or 1.0, isPassive and 0.23 or 0.82, isPassive and 0.08 or 0.0, 1)
    btn.subSpellString:SetTextColor(0.35, 0.20, 0.00, 1)
    btn:SetShown(shown == true)
    function btn:GetID() return id end
    function btn:UpdateButton()
        if self.isPassive then
            self.spellString:SetTextColor(0.32, 0.23, 0.08, 1)
        else
            self.spellString:SetTextColor(1.0, 0.82, 0.0, 1)
        end
        self.IconTexture:SetTexture("Interface\\Icons\\Trade_Tailoring")
    end
    return btn
end

local function MakeStatusBar(parent, shown)
    local bar = MakeWidget("StatusBar", nil, parent, true, false)
    bar.BGLeft = MakeWidget("Texture", nil, bar)
    bar.BGRight = MakeWidget("Texture", nil, bar)
    bar.BGMiddle = MakeWidget("Texture", nil, bar)
    bar.capLeft = MakeWidget("Texture", nil, bar)
    bar.capRight = MakeWidget("Texture", nil, bar)
    bar.capRight:Hide()
    bar.Bar = MakeWidget("Texture", nil, bar)
    bar.Bar:SetTexture("Interface\\Spellbook\\Professions-Progress-Fill")
    bar.capped = MakeWidget("Frame", nil, bar)
    bar.capped:Hide()
    bar.rankText = MakeWidget("FontString", nil, bar)
    bar.rankText:SetPoint("CENTER", bar, "CENTER", 0, 2)
    bar.rankText:SetTextColor(1, 1, 1, 1)
    bar:SetShown(shown == true)
    function bar:GetStatusBarTexture() return self.Bar end
    return bar
end

local function MakeCard(parent, isPrimary, learned, spell1Shown, spell2Shown, spell2Passive)
    local card = MakeWidget("Frame", nil, parent, true, false)
    card.ProfessionName = MakeWidget("FontString", nil, card)
    card.Rank = MakeWidget("FontString", nil, card)
    card.missingHeader = MakeWidget("FontString", nil, card)
    card.missingText = MakeWidget("FontString", nil, card)
    card.missingText:SetTextColor(0.10, 0.05, 0.05, 1)
    if isPrimary then
        card.specialization = MakeWidget("FontString", nil, card)
        card.specialization:SetTextColor(1.0, 0.82, 0.0, 1)
        card.ProfessionName:SetTextColor(1, 1, 1, 1)
        card.missingHeader:SetTextColor(0.85, 0.70, 0.60, 1)
        card.IconBorder = MakeWidget("Texture", nil, card)
        card.icon = MakeWidget("Texture", nil, card)
        card.icon:SetBlendMode("ADD")
        card.icon:SetAlpha(0.6)
        card.icon:SetDesaturated(true)
        card.icon:SetTexture(learned and "Interface\\Icons\\Trade_Tailoring" or "Interface\\Icons\\INV_Scroll_04")
        card.UnlearnButton = MakeWidget("Button", nil, card)
        card.UnlearnButton:SetShown(learned)
    else
        card.ProfessionName:SetTextColor(1.0, 0.82, 0.0, 1)
        card.missingHeader:SetTextColor(0.15, 0.10, 0.10, 1)
    end
    card.missingHeader:SetShown(not learned)
    card.missingText:SetShown(not learned)
    card.StatusBar = MakeStatusBar(card, learned)
    card.SpellButton1 = MakeSpellButton(card, 1, learned and spell1Shown, false)
    card.SpellButton2 = MakeSpellButton(card, 2, learned and spell2Shown, spell2Passive)
    return card
end

-- Ensure legacy globals are absent so parentKey resolution is genuinely tested.
_G.ProfessionsContentFrame = nil
_G.PrimaryProfession1, _G.PrimaryProfession2 = nil, nil
_G.SecondaryProfession1, _G.SecondaryProfession2, _G.SecondaryProfession3 = nil, nil, nil

local book = MakeWidget("Frame", "ProfessionsBookFrame", nil, true, false)
local page1 = MakeWidget("Texture", "ProfessionsBookPage1", book)
local page2 = MakeWidget("Texture", "ProfessionsBookPage2", book)
book.TitleContainer = MakeWidget("Frame", nil, book)
book.TitleContainer.TitleText = MakeWidget("FontString", nil, book.TitleContainer)
book.PortraitContainer = MakeWidget("Frame", nil, book)
book.PortraitContainer.portrait = MakeWidget("Texture", nil, book.PortraitContainer)
book.MainHelpButton = MakeWidget("Button", "ProfessionsBookFrameTutorialButton", book)
book.MainHelpButton.I = MakeWidget("Texture", nil, book.MainHelpButton)
book.MainHelpButton.Ring = MakeWidget("Texture", nil, book.MainHelpButton)
book.MainHelpButton.BigIPulse = MakeWidget("Texture", nil, book.MainHelpButton)
book.MainHelpButton.RingPulse = MakeWidget("Texture", nil, book.MainHelpButton)
book.MainHelpButton:SetHighlightTexture(MakeWidget("Texture", nil, book.MainHelpButton))
local nativeHelpHighlight = book.MainHelpButton:GetHighlightTexture()

local content = MakeWidget("Frame", nil, book, true, false)
book.ProfessionsContentFrame = content
content.PrimaryProfession1 = MakeCard(content, true, true, true, false, false)
content.PrimaryProfession2 = MakeCard(content, true, false, false, false, false)
content.SecondaryProfession1 = MakeCard(content, false, true, true, true, true)
content.SecondaryProfession2 = MakeCard(content, false, false, false, false, false)
content.SecondaryProfession3 = MakeCard(content, false, false, false, false, false)

function book:UpdateStatusBar(card, rank, maxRank, capped)
    card.StatusBar:Show()
    if rank == maxRank then card.StatusBar.capRight:Show() else card.StatusBar.capRight:Hide() end
    if capped then
        card.StatusBar.capped:Show()
        card.StatusBar.rankText:SetTextColor(1, 0.1, 0.1, 1)
    else
        card.StatusBar.capped:Hide()
        card.StatusBar.rankText:SetTextColor(1, 1, 1, 1)
    end
end

function book:FormatProfession(card, learned)
    if learned then
        card.missingHeader:Hide()
        card.missingText:Hide()
        if card.icon then card.icon:SetTexture("Interface\\Icons\\Trade_Alchemy") end
        self:UpdateStatusBar(card, 25, 75, false)
        card.SpellButton1:Show()
        card.SpellButton1:UpdateButton()
        card.SpellButton2:Hide()
    else
        card.missingHeader:Show()
        card.missingText:Show()
        if card.icon then card.icon:SetTexture("Interface\\Icons\\INV_Scroll_04") end
        card.StatusBar:Hide()
        card.SpellButton1:Hide()
        card.SpellButton2:Hide()
    end
end

-- Freeze Blizzard frames so any accidental addon field write immediately fails.
FreezeBlizzardFields(book)
FreezeBlizzardFields(content)
FreezeBlizzardFields(book.MainHelpButton)
for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1",
    "SecondaryProfession2", "SecondaryProfession3" }) do
    local card = content[key]
    FreezeBlizzardFields(card)
    FreezeBlizzardFields(card.StatusBar)
    FreezeBlizzardFields(card.SpellButton1)
    FreezeBlizzardFields(card.SpellButton2)
end

-- Apply Retail Professions Book skin.
local ok, reason = NS.MajorWindows.Apply("blizzardWindows")
Check(ok and (reason == "applied" or reason == "partial"),
    "MajorWindows.Apply did not apply Retail ProfessionsBookFrame: " .. tostring(reason))

-- Chrome, portrait & tutorial button.
Check(not page1:IsShown() and not page2:IsShown(), "book parchment pages stayed visible")
Check(not book.PortraitContainer.portrait:IsShown(), "overhanging portrait stayed visible")
Check(not book.MainHelpButton.Ring:IsShown() and not book.MainHelpButton.I:IsShown(),
    "tutorial button native gold ring/icon stayed visible")
Check(select(4, book.MainHelpButton.BigIPulse:GetVertexColor()) == 0
    and select(4, book.MainHelpButton.RingPulse:GetVertexColor()) == 0,
    "tutorial pulse textures were not vertex-alpha suppressed")
Check(surfaces[book.MainHelpButton] and surfaces[book.MainHelpButton].spec.inset == 22,
    "tutorial button did not receive centered 20x20 button surface")

-- Cards & divider.
Check(surfaces[content] and surfaces[content].spec.fillVisible == false,
    "ProfessionsContentFrame did not keep transparent edge surface")
for _, key in ipairs({ "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1",
    "SecondaryProfession2", "SecondaryProfession3" }) do
    local card = content[key]
    local s = surfaces[card]
    Check(s and s.visible and s.spec.role == "card" and s.spec.keepGlassFill == false
        and s.spec.forceEdge == true, key .. " did not get a styled card surface")
end
local divider
for _, region in ipairs(frameState[content].regions) do
    local rs = frameState[region]
    if rs.layer == "ARTWORK" and rs.height == 1 then divider = region end
end
Check(divider ~= nil and divider:IsShown(),
    "section divider between Primary and Secondary professions was not created")

-- Primary icons (learned vibrant vs unlearned dimmed) + IconSkin borders.
local p1, p2 = content.PrimaryProfession1, content.PrimaryProfession2
Check(not p1.IconBorder:IsShown() and NS.IconSkin.GetState(p1) ~= nil,
    "PrimaryProfession1 IconBorder was not replaced by IconSkin")
Check(p1.icon:GetBlendMode() == "BLEND" and not p1.icon:IsDesaturated() and p1.icon:GetAlpha() == 1,
    "learned PrimaryProfession1 icon stayed washed-out/desaturated")
Check(Near(frameState[p1.icon].texCoords[1], 0.08) and Near(frameState[p1.icon].texCoords[2], 0.92),
    "PrimaryProfession1 icon was not cleanly cropped")
Check(p2.icon:GetBlendMode() == "BLEND" and p2.icon:IsDesaturated() and Near(p2.icon:GetAlpha(), 0.45),
    "unlearned PrimaryProfession2 icon was not styled as dimmed desaturated scroll")

-- Readability & drop shadows on dark backgrounds.
local s1, s2, s3 = content.SecondaryProfession1, content.SecondaryProfession2, content.SecondaryProfession3
Check(ColorIs(frameState[p1.ProfessionName].rgba, palette.title), "PrimaryProfession1 title not themed")
Check(ColorIs(frameState[p1.Rank].rgba, palette.muted), "PrimaryProfession1 Rank not themed")
Check(ColorIs(frameState[p1.specialization].rgba, palette.accentAlt), "specialization not themed")
Check(ColorIs(frameState[p2.missingHeader].rgba, palette.title)
    and ColorIs(frameState[p2.missingText].rgba, palette.muted),
    "PrimaryProfession2 missing text remained dark brown")
Check(ColorIs(frameState[s2.missingHeader].rgba, palette.title)
    and ColorIs(frameState[s2.missingText].rgba, palette.muted)
    and ColorIs(frameState[s3.missingHeader].rgba, palette.title)
    and ColorIs(frameState[s3.missingText].rgba, palette.muted),
    "Secondary unlearned titles/descriptions remained dark on dark")
Check(ColorIs(frameState[s1.ProfessionName].rgba, palette.title),
    "Secondary learned ProfessionName stayed raw Blizzard yellow")
local ox, oy = s2.missingText:GetShadowOffset()
local _, _, _, sa = s2.missingText:GetShadowColor()
Check(ox == 1 and oy == -1 and Near(sa, 0.85), "missingText did not get a readable drop shadow")

-- Progress bar skinning.
Check(surfaces[p1.StatusBar] and surfaces[p1.StatusBar].spec.role == "input"
    and surfaces[p1.StatusBar].spec.inset == -1, "StatusBar did not get dark-track surface")
for _, piece in ipairs({ "BGLeft", "BGRight", "BGMiddle", "capLeft", "capRight" }) do
    Check(not p1.StatusBar[piece]:IsShown(), "StatusBar piece " .. piece .. " stayed visible")
end
Check(p1.StatusBar.Bar:GetTexture() == NS.path .. "Media\\Bars\\MSUF_Smooth.tga",
    "StatusBar fill texture was not replaced with MSUF_Smooth")
Check(ColorIs(frameState[p1.StatusBar.Bar].rgba, palette.accentBright),
    "StatusBar fill was not tinted with accentBright")
local _, _, _, _, rankY = p1.StatusBar.rankText:GetPoint(1)
Check(rankY == 0 and ColorIs(frameState[p1.StatusBar.rankText].rgba, palette.title),
    "StatusBar rankText was not centered and themed")

-- Secure SpellButtons: zero regions created directly on secure buttons,
-- owned border frame lives on parent card and mirrors button visibility.
Check(frameState[p1.SpellButton1].createdTextures == 0 and frameState[s1.SpellButton2].createdTextures == 0,
    "created textures directly on explicitly protected SpellButton")
Check(Near(frameState[p1.SpellButton1.IconTexture].texCoords[1], 0.08),
    "SpellButton IconTexture was not cropped")
Check(ColorIs(frameState[p1.SpellButton1.spellString].rgba, palette.text),
    "active SpellButton spellString was not themed as readable text")
Check(ColorIs(frameState[s1.SpellButton2.spellString].rgba, palette.muted),
    "passive SpellButton spellString remained dark brown")
Check(ColorIs(frameState[s1.SpellButton2.subSpellString].rgba, palette.muted),
    "SpellButton subSpellString remained dark brown")

local p1OwnedBorders, p2OwnedBorders = 0, 0
for _, child in ipairs(frameState[p1].children) do
    if child ~= p1.StatusBar and child ~= p1.SpellButton1 and child ~= p1.SpellButton2
        and child ~= p1.UnlearnButton and child:IsShown() then
        Check(frameState[child].mouseEnabled == false, "owned spell border intercepted mouse clicks")
        p1OwnedBorders = p1OwnedBorders + 1
    end
end
for _, child in ipairs(frameState[p2].children) do
    if child ~= p2.StatusBar and child ~= p2.SpellButton1 and child ~= p2.SpellButton2
        and child ~= p2.UnlearnButton and child:IsShown() then
        p2OwnedBorders = p2OwnedBorders + 1
    end
end
Check(p1OwnedBorders == 1 and p2OwnedBorders == 0,
    "owned spell borders did not match visible SpellButtons (expected 1 on p1, 0 on p2)")

-- Dynamic Blizzard update hooks: learn, max-rank capRight, trial cap, passive
-- UpdateButton and unlearn.
book:FormatProfession(p2, true)
Check(not p2.icon:IsDesaturated() and p2.icon:GetAlpha() == 1,
    "learning PrimaryProfession2 did not update icon to full color")
Check(ColorIs(frameState[p2.SpellButton1.spellString].rgba, palette.text),
    "learning PrimaryProfession2 did not re-theme SpellButton1 text")

book:UpdateStatusBar(p1, 75, 75, false)
Check(not p1.StatusBar.capRight:IsShown(), "max-rank UpdateStatusBar revealed Blizzard capRight")
Check(ColorIs(frameState[p1.StatusBar.rankText].rgba, palette.title),
    "UpdateStatusBar reverted rankText away from theme title color")

book:UpdateStatusBar(p1, 20, 75, true)
Check(ColorIs(frameState[p1.StatusBar.rankText].rgba, { 1, 0.1, 0.1 }),
    "trial-capped UpdateStatusBar lost Blizzard red warning color")
book:UpdateStatusBar(p1, 20, 75, false)
Check(ColorIs(frameState[p1.StatusBar.rankText].rgba, palette.title),
    "clearing trial cap did not restore theme rankText color")

s1.SpellButton2:UpdateButton()
Check(ColorIs(frameState[s1.SpellButton2.spellString].rgba, palette.muted),
    "UpdateButton reverted passive spell label back to dark brown")

book:FormatProfession(p1, false)
Check(p1.icon:IsDesaturated() and Near(p1.icon:GetAlpha(), 0.45),
    "unlearning PrimaryProfession1 did not dim its scroll icon")
local p1VisibleAfterUnlearn = 0
for _, child in ipairs(frameState[p1].children) do
    if child ~= p1.StatusBar and child ~= p1.SpellButton1 and child ~= p1.SpellButton2
        and child ~= p1.UnlearnButton and child:IsShown() then
        p1VisibleAfterUnlearn = p1VisibleAfterUnlearn + 1
    end
end
Check(p1VisibleAfterUnlearn == 0, "unlearning PrimaryProfession1 left spell border visible")

-- Live theme/color/appearance refresh.
palette.title = { 0.80, 0.90, 0.99, 1 }
palette.muted = { 0.55, 0.65, 0.75, 1 }
palette.iconBorder = { 0.90, 0.30, 0.30, 1 }
NS.DB.theme.iconBorderStyle = "off"
NS.MajorWindows.OnThemeChanged(nil, "color", "title")
NS.MajorWindows.OnThemeChanged(nil, "appearance", "iconBorderStyle")
FlushJobs()
Check(ColorIs(frameState[p2.ProfessionName].rgba, palette.title)
    and ColorIs(frameState[s2.missingText].rgba, palette.muted),
    "live theme color change did not refresh ProfessionsBook text colors")
local s1VisibleWhenBordersOff = 0
for _, child in ipairs(frameState[s1].children) do
    if child ~= s1.StatusBar and child ~= s1.SpellButton1 and child ~= s1.SpellButton2 and child:IsShown() then
        s1VisibleWhenBordersOff = s1VisibleWhenBordersOff + 1
    end
end
Check(s1VisibleWhenBordersOff == 0, "iconBorderStyle=off did not hide owned spell borders")
NS.DB.theme.iconBorderStyle = "theme"
NS.DB.theme.iconBorderThickness = 2
NS.MajorWindows.OnThemeChanged(nil, "appearance", "iconBorderThickness")
FlushJobs()
local s1VisibleWhenBordersOn = 0
for _, child in ipairs(frameState[s1].children) do
    if child ~= s1.StatusBar and child ~= s1.SpellButton1 and child ~= s1.SpellButton2 and child:IsShown() then
        s1VisibleWhenBordersOn = s1VisibleWhenBordersOn + 1
    end
end
Check(s1VisibleWhenBordersOn == 2, "re-enabling icon borders did not restore both secondary spell borders")

-- Combat safety: hooks keep unprotected text readable and defer protected work.
locked = true
book:FormatProfession(p1, true)
Check(ColorIs(frameState[p1.SpellButton1.spellString].rgba, palette.text),
    "combat FormatProfession left active spell label unskinned")
Check(deferredCombat["major-windows:professions-book"] ~= nil,
    "combat FormatProfession did not queue post-combat refresh")
locked = false
local combatJob = deferredCombat["major-windows:professions-book"]
deferredCombat["major-windows:professions-book"] = nil
combatJob()
Check(not p1.icon:IsDesaturated() and p1.icon:GetAlpha() == 1,
    "post-combat refresh did not finish styling PrimaryProfession1")

-- Full reversible Disable & clean re-Enable cycle.
Check(NS.MajorWindows.Disable("blizzardWindows"), "MajorWindows.Disable failed")
Check(page1:IsShown() and page2:IsShown(), "Disable did not restore parchment pages")
Check(book.PortraitContainer.portrait:IsShown(), "Disable did not restore portrait")
Check(book.MainHelpButton.Ring:IsShown() and book.MainHelpButton.I:IsShown(),
    "Disable did not restore tutorial button ring/icon")
Check(book.MainHelpButton:GetHighlightTexture() == nativeHelpHighlight,
    "Disable did not restore tutorial button highlight texture")
Check(not divider:IsShown(), "Disable did not hide section divider")
Check(p1.IconBorder:IsShown() and p1.icon:GetBlendMode() == "ADD"
    and p1.icon:IsDesaturated() and Near(p1.icon:GetAlpha(), 0.6),
    "Disable did not restore PrimaryProfession1 icon and IconBorder")
local ulx, uly, _, _, _, _, lrx, lry = p1.icon:GetTexCoord()
Check(Near(ulx, 0) and Near(uly, 0) and Near(lrx, 1) and Near(lry, 1),
    "Disable did not restore PrimaryProfession1 icon texcoords")
Check(p1.StatusBar.BGLeft:IsShown() and p1.StatusBar.capLeft:IsShown(),
    "Disable did not restore StatusBar native chrome")
Check(p1.StatusBar.Bar:GetTexture() == "Interface\\Spellbook\\Professions-Progress-Fill",
    "Disable did not restore StatusBar fill texture")
local _, _, _, _, restoredRankY = p1.StatusBar.rankText:GetPoint(1)
Check(restoredRankY == 2, "Disable did not restore rankText anchor offset")
Check(ColorIs(frameState[s2.missingHeader].rgba, { 0.15, 0.10, 0.10 })
    and ColorIs(frameState[s2.missingText].rgba, { 0.10, 0.05, 0.05 }),
    "Disable did not restore native secondary text colors")
local rx, ry = s2.missingText:GetShadowOffset()
Check(rx == 0 and ry == 0, "Disable did not restore native drop shadow offset")
Check(NS.IconSkin.GetOwner(p1) == nil, "Disable did not disable PrimaryProfession1 IconSkin")

-- Re-enable after disable works cleanly with no stale state.
Check(NS.MajorWindows.Apply("blizzardWindows"), "re-enabling after Disable failed")
Check(not page1:IsShown() and surfaces[p1].visible and divider:IsShown(),
    "re-enabling after Disable did not re-apply ProfessionsBook skin")
Check(NS.MajorWindows.Disable("blizzardWindows"), "final Disable failed")

print(("suite_skin_professions_book_contract: %d checks passed"):format(checks))
