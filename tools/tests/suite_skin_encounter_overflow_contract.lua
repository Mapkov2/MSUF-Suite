-- The breadcrumb overflow button of the dungeon journal, with the real window pass,
-- control skin and surfaces. NavBarTemplate draws its symbol into the button's three
-- state textures (NavigationBar.xml); it has no icon region and no text.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message) checks = checks + 1 assert(value, message) end
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return false end
hooksecurefunc = function(target, method, callback)
    if type(target) == "string" then target, method, callback = _G, target, method end
    local original = assert(target[method], method)
    target[method] = function(...) original(...) callback(...) end
end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
C_Timer = { After = function(_, callback) callback() end,
    NewTimer = function(_, callback) callback() return { Cancel = Noop } end }
Enum = { UITextureSliceMode = { Stretched = 1 } }
EventRegistry = { RegisterCallback = Noop, UnregisterCallback = Noop }
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
DropdownButtonMixin = { Event = { OnMenuOpen = "open", OnMenuClose = "close" } }
NavBar_CheckLength, EncounterJournal_SetTab = Noop, Noop

-- Region alpha and vertex alpha are one value in the client (Cosmetics.lua).
local function Region(kind, parent)
    local region = { kind = kind, parent = parent, children = {}, shown = true, alpha = 1 }
    for _, method in ipairs({ "SetTexture", "SetGradient", "ClearTextureSlice", "SetTextureSliceMargins",
        "SetTextureSliceMode", "SetDrawLayer", "ClearAllPoints", "SetPoint", "HookScript", "SetTextColor", "SetText" }) do
        region[method] = Noop
    end
    function region:IsForbidden() return false end
    function region:IsProtected() return false, false end
    function region:GetObjectType() return self.kind end
    function region:GetName() return self.name end
    function region:GetParent() return self.parent end
    function region:GetChildren() return unpack(self.children) end
    function region:GetRegions() end
    function region:IsShown() return self.shown end
    region.IsVisible = region.IsShown
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:GetAlpha() return self.alpha end
    function region:SetAlpha(alpha) self.alpha = alpha end
    function region:GetVertexColor() return 1, 1, 1, self.alpha end
    function region:SetVertexColor(_, _, _, alpha) self.alpha = alpha or 1 end
    function region:CreateTexture() return Region("Texture", self) end
    function region:CreateFontString() return Region("FontString", self) end
    if parent and kind ~= "Texture" and kind ~= "FontString" then parent.children[#parent.children + 1] = region end
    return region
end
local STATES = { "Normal", "Pushed", "Highlight" }
local function Button(parent)
    local button = Region("Button", parent)
    button.native = {}
    for _, name in ipairs(STATES) do
        local current = Region("Texture", button)
        button.native[name] = current
        button["Get" .. name .. "Texture"] = function() return current end
        button["Set" .. name .. "Texture"] = function(_, texture) current = texture end
    end
    return button
end
CreateFrame = function(kind) return Region(kind) end
UIParent = Region("Frame")

for _, client in ipairs({ "Mainline", "Forever" }) do
    local dropdowns = {}
    local NS = { path = "", Client = { isForever = client == "Forever", IsAddOnLoaded = function() return true end },
        L = setmetatable({}, { __index = function(_, key) return key end }),
        IsCombatLocked = InCombatLockdown, CombatGate = { Cancel = Noop, RunOrDefer = function(_, callback) callback() return true end },
        BlizzardYellow = { TrackFrame = Noop, TrackMenuSelection = Noop }, WindowActionSkin = { DisableOwner = Noop },
        IconSkin = { DisableOwner = Noop, GetOwner = Noop }, ScrollBarSkin = { Apply = Noop, DisableOwner = Noop },
        SuiteOwnership = { Owns = Noop, IsBagShell = Noop },
        WindowControls = { TrackFocus = Noop, Attach = Noop, DisableOwner = Noop, IsPrivateControl = Noop } }
    for _, owner in ipairs({ "CharacterDetails", "CharacterStats", "EQoLCharacter" }) do NS[owner] = { IsHost = Noop } end
    NS.Checkmarks = { GetWindowAction = Noop, TrackButton = Noop, TrackFrame = Noop, UntrackOwner = Noop,
        IsDropdown = function(button) return button.GetMenuDescription ~= nil end,
        TrackDropdown = function(button, owner)
            local dropdown = button.GetMenuDescription ~= nil
            if dropdown then dropdowns[button] = owner end
            return dropdown, dropdown
        end,
        UntrackDropdown = function(button) dropdowns[button] = nil end }
    local function Load(path) assert(loadfile(root .. "/MSUF_Suite_Skin/" .. path))("MSUF_Suite_Skin", NS) end
    Load("Core/Defaults.lua")
    Load("Core/DefaultsLooks.lua")
    NS.DB = NS.CopyValue(NS.Defaults)
    for _, path in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Core/Theme.lua",
        "../MSUF_Suite/Appearance/Cosmetics.lua", "Rendering/Geometry.lua", "Rendering/Surface.lua", "Rendering/ControlSkin.lua",
        "Adapters/AdapterKit.lua", "Adapters/AdapterTextColors.lua", "Adapters/GenericWindows.lua",
        "Adapters/GenericWindowsNodes.lua", "Adapters/GenericWindowsFrames.lua", "Adapters/EncounterJournalPanels.lua",
        "Adapters/EncounterJournal.lua" }) do Load(path) end
    NS.GenericWindows.Disable = Noop -- GenericWindowsCatalog.lua

    local journal = Region("Frame", UIParent)
    journal.encounter = Region("Frame", journal)
    journal.encounter.info = Region("Frame", journal.encounter)
    local nav = Region("Frame", journal)
    local home, overflow = Button(nav), Button(nav)
    overflow.GetMenuDescription = Noop
    journal.navBar, nav.navList, nav.home, nav.overflow = nav, { home }, home, overflow
    local function Glyph(when)
        for _, name in ipairs(STATES) do
            local art = overflow["Get" .. name .. "Texture"](overflow)
            Check(art == overflow.native[name] and art:GetAlpha() == 1,
                ("%s: the overflow button lost its symbol (%s texture, %s)"):format(client, name, when))
        end
    end
    Check(NS.EncounterJournalSkin.Apply(journal, "journal"), client .. ": the journal was not skinned")
    Glyph("first opening")
    local surface = NS.Registry.GetSurface(overflow)
    Check(surface and surface.visible and surface.spec.role == "button", client .. ": the overflow button has no plate")
    Check(dropdowns[overflow] == "journal", client .. ": the menu of the overflow button lost its skin")
    Check(home:GetNormalTexture():GetAlpha() == 0 and home:GetPushedTexture() ~= home.native.Pushed,
        client .. ": a breadcrumb kept Blizzard's art")
    NavBar_CheckLength(nav)
    NS.EncounterJournalSkin:OnThemeChanged()
    NS.ControlSkin.RefreshOwner("journal")
    Glyph("look change")
    NS.EncounterJournalSkin.Disable(journal, "journal")
    Glyph("skin off")
    Check(not surface.visible and home:GetPushedTexture() == home.native.Pushed, client .. ": the journal kept its skin")
end
print(("Encounter journal overflow button: %d checks passed (Retail and Forever)"):format(checks))
