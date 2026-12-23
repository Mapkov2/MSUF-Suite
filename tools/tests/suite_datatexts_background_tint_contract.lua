-- A data bar's plain background shows the chosen color and opacity after its
-- background texture is gone, on Retail and WoW Forever: the texture is taken
-- away, the profile changes, or a new bar reuses the frame of a deleted one.
-- As in the client, a region multiplies its texture or solid color with its
-- vertex color, and that tint survives a change of either.
local root = assert(arg[1], "suite root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local ID, KEY, PATH = "dataTexts", "TestTexture", "Interface\\AddOns\\Test\\Media\\bar.tga"

local tintWrites
local function Start(flavor)
    local W = H.New(root, flavor, { beforeModules = function(world)
        local G = world.G
        G.GetFramerate = function() return 60 end
        G.PlayerHasToy = function() return false end
        G.C_Item = { GetItemCount = function() return 0 end }
        G.MSUF_ResolveStatusbarTextureKey = function(key) return key == KEY and PATH or nil end
        local region = getmetatable(G.UIParent:CreateTexture()).__index
        function region:SetTexture(path) self.texture, self.color = path, nil return true end
        function region:SetColorTexture(r, g, b, a) self.texture, self.color = nil, { r, g, b, a or 1 } end
        function region:SetVertexColor(r, g, b, a)
            tintWrites, self.vertex = tintWrites + 1, { r, g, b, a or 1 }
        end
    end })
    tintWrites = 0
    local S = W.S
    S.Config(ID).enabled = false
    W.LoadAddon("MSUF_Suite_DataTexts")
    S.Start()
    -- One clock keeps every other source out of this test.
    local values = { enabled = true, customColors = true, backgroundColor = "ff3366", backgroundOpacity = 50, bar1Slot1 = 6 }
    for slot = 2, 6 do values["bar1Slot" .. slot] = 1 end
    assert(S.SetMany(ID, values))
    return W, S, assert(S.instances[ID])
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W, S, M = Start(flavor)
    local NS, config = W.Suite, S.Config(ID)
    -- What the player sees of a background; path nil asks for a plain one.
    local function Shows(bar, path, alpha, step)
        local region = M.bars[bar].background
        assert(region:IsShown() and region.texture == path, flavor .. ": " .. step .. ": wrong kind of background")
        local base, tint, want = region.color or { 1, 1, 1, 1 }, region.vertex or { 1, 1, 1, 1 }, { 1, .2, .4, alpha }
        for i = 1, 4 do
            local got = base[i] * tint[i]
            assert(math.abs(got - want[i]) < .002,
                ("%s: %s: background channel %d is %.3f instead of %.3f"):format(flavor, step, i, got, want[i]))
        end
    end
    local function Texture(key) assert(S.Set(ID, "backgroundTexture", key)) end

    Shows(1, nil, .5, "plain background")
    Texture(KEY)
    Shows(1, PATH, .5, "texture chosen")
    Texture("")
    Shows(1, nil, .5, "Module default chosen again")

    -- Repainting a plain background leaves the tint alone.
    tintWrites = 0
    assert(S.Set(ID, "backgroundOpacity", 80))
    Shows(1, nil, .8, "other opacity")
    assert(tintWrites == 0, flavor .. ": a plain background was tinted again")

    -- The texture goes while the color fade covers the background.
    Texture(KEY)
    assert(S.Set(ID, "backgroundGradient", true))
    assert(not M.bars[1].background:IsShown(), "the color fade did not replace the background")
    Texture("")
    assert(S.Set(ID, "backgroundGradient", false))
    Shows(1, nil, .8, "fade turned off without a texture")

    -- Another profile brings its own settings of the module.
    local modules, plain = NS.DB.suite.modules, {}
    for key, value in pairs(config) do plain[key] = value end
    Texture(KEY)
    modules[ID] = plain
    S.ApplyAll()
    W.Step()
    config = S.Config(ID)
    assert(config.backgroundTexture == "", "the other profile was not applied")
    Shows(1, nil, .8, "profile without a texture")

    -- A deleted bar with its own texture leaves its frame to the next new bar.
    local function AddBar()
        local id = assert(NS.DataTextNextBarID(config))
        local values = NS.DataTextBarCreationValues(config, id)
        values["bar" .. id .. "Slot1"] = 6
        for slot = 2, 6 do values["bar" .. id .. "Slot" .. slot] = 1 end
        assert(S.SetMany(ID, values))
        return id, M.bars[id].background
    end
    local id, region = AddBar()
    local own = { ["bar" .. id .. "StyleOverride"] = true }
    for key, value in pairs({ customColors = true, backgroundColor = "ff3366", backgroundOpacity = 80, backgroundTexture = KEY }) do
        own[NS.DataTextBarStyleKey(id, key)] = value
    end
    assert(S.SetMany(ID, own))
    Shows(id, PATH, .8, "own texture of a bar")
    assert(S.SetMany(ID, NS.DataTextBarRemovalValues(config, id)))
    local reused, again = AddBar()
    assert(again == region, "the new bar did not reuse the frame")
    Shows(reused, nil, .8, "new bar on the frame of a deleted bar")
end
print("DataTexts background tint passed")
