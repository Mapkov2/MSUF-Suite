-- Native art the skin replaces stays away while Blizzard keeps writing its alpha. In the client vertex alpha and
-- region alpha are one value (suite_skin_solid_surfaces_contract.lua, SimpleRegionAPIDocumentation.lua), so a zero
-- lasts only until the next SetAlpha:
--   * spell book rows: SpellBookItemMixin OnIconEnter and OnIconLeave set the backplate's alpha;
--   * Blizzard's damage meter: every list rebuild, also in a fight, sets each row up again (DamageMeterEntryMixin
--     SetStyle: new background atlas, all background regions to alpha 1, the edge shown), and Edit Mode's
--     "Background Transparency" sets the window background's alpha.
-- Disable gives the art back as Blizzard left it. Real Safety, Cosmetics, AdapterKit, PlayerSpells and DamageMeter.
local root = assert(arg[1], "Suite root required")
local function Noop() end
local function False() return false end

securecallfunction = function(callback, ...) return callback(...) end
hooksecurefunc = Noop
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
EventRegistry = { RegisterCallback = Noop, UnregisterCallback = Noop }
UnitClass = function() return "Warrior", "WARRIOR" end -- no ranks checkbox
local combat = false
InCombatLockdown = function() return combat end

local function Texture(atlas, alpha, shown)
    local texture = { atlas = atlas, alpha = alpha or 1, shown = shown ~= false, IsForbidden = False }
    function texture:GetObjectType() return "Texture" end
    function texture:SetVertexColor(_, _, _, a) self.alpha = a or 1 end
    function texture:GetVertexColor() return 1, 1, 1, self.alpha end
    function texture:SetAlpha(value) self.alpha = value end
    function texture:GetAlpha() return self.alpha end
    function texture:SetAtlas(value) self.atlas = value end
    function texture:GetAtlas() return self.atlas end
    function texture:SetTexture(value) assert(value == nil); self.atlas = nil end
    function texture:GetTexture() return self.atlas and 1 or nil end
    function texture:Show() self.shown = true end
    function texture:Hide() self.shown = false end
    function texture:SetShown(value) self.shown = value end
    function texture:IsShown() return self.shown end
    return texture
end
-- What the player sees of it.
local function Drawn(texture) return texture.shown and texture.atlas and texture.alpha or 0 end
local function Frame()
    return { IsForbidden = False, IsProtected = False, HookScript = Noop, CreateTexture = Noop,
        IsShown = function() return true end, IsVisible = function() return true end, GetObjectType = function() return "Frame" end }
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local NS = {
        Client = { isForever = client == "Forever", IsGamepadUI = False },
        L = setmetatable({}, { __index = function(_, key) return key end }),
        DB = { skins = {}, hud = { damageMeterWindows = true, damageMeterRows = true, damageMeterDetails = true } },
        IsCombatLocked = function() return combat end,
        CombatGate = { RunOrDefer = Noop, Cancel = Noop },
        Registry = { AddListener = Noop, RemoveListener = Noop, GetSurface = Noop, QueueJob = function(job) job() end },
        Theme = { GetColor = function() return 1, 1, 1, 1 end },
        BlizzardYellow = { directStates = {} },
        ControlSkin = { MarkFixedButtonSpec = function(spec) return spec end, states = {}, Refresh = Noop, DisableOwner = Noop },
        GenericWindows = { ApplyFrame = function() return true end, Disable = Noop },
        Checkmarks = { GetWindowAction = Noop, TrackButton = Noop, UntrackOwner = Noop, UntrackButton = Noop, buttonOwners = {} },
        WindowActionSkin = { SyncNativeVisual = Noop, DisableOwner = Noop },
        WindowControls = { TrackFocus = Noop, Attach = Noop },
        SpellLearning = { Attach = Noop, Hide = Noop },
        Surface = { Attach = function() return {} end, Ensure = function() return {} end, SetVisible = Noop },
    }
    assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", NS)
    assert(loadfile(root .. "/MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite", NS)
    for _, file in ipairs({ "AdapterKit", "AdapterTextColors", "PlayerSpells", "DamageMeter" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/" .. file .. ".lua"))("MSUF_Suite_Skin", NS)
    end
    local function Gone(texture, step)
        assert(Drawn(texture) == 0, client .. " " .. step .. ": Blizzard's art is drawn at " .. Drawn(texture))
    end

    -- Spell book: a row of the shown page and a row that first shows up in a fight.
    local function SpellRow()
        local row = Frame()
        row.Button, row.TextContainer, row.Backplate = Frame(), Frame(), Texture("spellbook-item-backplate", 0.25)
        row.Button.Border = Texture("spellbook-item-iconframe")
        return row
    end
    local spells, book, talents, row = Frame(), Frame(), Frame(), SpellRow()
    local rows = { row }
    spells.SpellBookFrame, spells.TalentsFrame, book.PagedSpellsFrame = book, talents, Frame()
    talents.OverlayBackgroundRight = Texture("talents-background", 0)
    function book.PagedSpellsFrame:GetFrames() return rows end
    assert(NS.PlayerSpellsSkin.Apply(spells, "playerSpells"))
    row.Backplate:SetAlpha(1) -- OnIconEnter
    Gone(row.Backplate, "mouse over a spell")
    row.Backplate:SetAlpha(0.25) -- OnIconLeave
    Gone(row.Backplate, "mouse left the spell")
    Gone(row.Button.Border, "spell button")
    talents.OverlayBackgroundRight:SetAlpha(0.7) -- the talent page's animation
    Gone(talents.OverlayBackgroundRight, "animated talent art")
    combat = true
    local fresh = SpellRow()
    rows[2] = fresh
    NS.PlayerSpellsSkin:OnDisplayedSpellsChanged()
    fresh.Backplate:SetAlpha(1)
    Gone(fresh.Backplate, "a spell row first shown in combat")
    combat = false
    assert(NS.PlayerSpellsSkin.Disable(spells, "playerSpells"))
    assert(Drawn(row.Backplate) == 0.25 and Drawn(row.Button.Border) == 1 and Drawn(talents.OverlayBackgroundRight) == 0.7,
        client .. ": the spell book did not get its art back")

    -- Damage meter.
    local entry, list = Frame(), Frame()
    local bar = Frame()
    entry.StatusBar = bar
    bar.Background, bar.BackgroundEdge = Texture("ui-damagemeters-bar-shadowbg"), Texture("ui-damagemeters-bar-shadowedge")
    bar.BackgroundRegions = { bar.Background, bar.BackgroundEdge }
    local callback, owner
    function list:RegisterCallback(_, handler, target) callback, owner = handler, target end
    function list:UnregisterCallback() end
    function list:ForEachFrame(visit) visit(entry) end
    local window, meter = Frame(), Frame()
    window.Header, window.MinimizeContainer = Texture("ui-damagemeters-header-bar"), Frame()
    window.MinimizeContainer.ScrollBox = list
    window.MinimizeContainer.Background = Texture("damagemeters-background", 0.5)
    meter.windowDataList = { { sessionWindow = window } }
    local function Rebuild()
        for _, region in ipairs(bar.BackgroundRegions) do region:SetAlpha(1) end
        bar.Background:SetAtlas("ui-damagemeters-bar-shadowbg")
        bar.BackgroundEdge:SetShown(true)
        callback(owner, entry)
    end
    local function RowGone(step)
        Gone(bar.Background, step .. ", bar background")
        Gone(bar.BackgroundEdge, step .. ", bar edge")
    end
    assert(NS.DamageMeterSkin.Apply(meter, "damageMeter"))
    Rebuild()
    RowGone("list rebuilt")
    combat = true
    Rebuild()
    RowGone("list rebuilt in combat")
    combat = false
    window.MinimizeContainer.Background:SetAlpha(0.6)
    Gone(window.MinimizeContainer.Background, "window transparency changed in Edit Mode")
    Gone(window.Header, "window header")
    assert(NS.DamageMeterSkin.Disable(meter, "damageMeter"))
    assert(Drawn(bar.Background) == 1 and Drawn(bar.BackgroundEdge) == 1 and bar.BackgroundEdge.atlas == "ui-damagemeters-bar-shadowedge"
        and Drawn(window.Header) == 1 and Drawn(window.MinimizeContainer.Background) == 0.6,
        client .. ": the damage meter did not get its art back")
end
print("Suite skin native alpha: spell book and damage meter art stays away on both clients")
