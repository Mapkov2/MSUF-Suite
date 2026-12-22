-- The chat's "Background texture" and "Border texture" carry their colour on the vertices, and a texture draws its
-- content times its vertex colour. Without a texture again, panel, window border and tab border must show exactly
-- the plain colours of before: live and in the menu preview, with round corners, and when the border was off
-- meanwhile. A repaint without a change tints a plain chat never and a textured one once.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end

-- SetTexture and SetColorTexture replace the content and leave the vertex colour alone (Blizzard_NamePlates.xml
-- declares white border pieces, Blizzard_NamePlates.lua colours them through SetVertexColor).
local function ClientTexture(texture)
    local white = { 1, 1, 1, 1 }
    texture.fill, texture.vertex, texture.tints = white, white, 0
    function texture:SetTexture(image) self.image, self.fill = image, white end
    function texture:SetColorTexture(r, g, b, a) self.image, self.fill = nil, { r, g, b, a or 1 } end
    function texture:SetVertexColor(r, g, b, a) self.vertex, self.tints = { r, g, b, a or 1 }, self.tints + 1 end
    function texture:ClearTextureSlice() self.sliced = nil end
    return texture
end
local function Drawn(texture)
    local out = {}
    for i = 1, 4 do out[i] = ("%.3f"):format(texture.fill[i] * texture.vertex[i]) end
    return table.concat(out, " ")
end

-- The menu's sample regions (Pages/Chat/ChatPreview.lua) on the fixture's frames.
local function SampleParts(F)
    local function Tab()
        local tab = F.Frame("SampleTab")
        tab.Text = tab:CreateFontString()
        return tab
    end
    local sample = F.Frame("Sample")
    local line = sample:CreateFontString()
    line.SetSpacing = function() end
    local parts = { sample = sample, tabGroup = F.Frame(), sidebar = F.Frame(), copy = F.Frame(), input = F.Frame(),
        prompt = sample:CreateFontString(), fonts = {}, tabs = { Tab(), Tab() }, icons = {}, messageLines = { line } }
    for i = 1, 7 do parts.icons[i] = F.Frame() end
    return parts
end

-- The Skin's engine with one round window shape (Rendering/Geometry.lua): a sliced asset its caller tints.
local function SkinEngine()
    return { addonName = "MSUF_Suite_Skin", DB = { geometry = {} }, Geometry = {
        SuiteRevision = function() return 1 end, LookControlShape = function() return 1 end,
        Resolve = function() return { fill = "Round" } end,
        ConfigureShape = function(texture, asset) texture:SetTexture(asset) texture.sliced = true end,
    } }
end

local CONFIG = { panelColor = "575b58", panelAlpha = 80, borderColor = "9f8960", borderAlpha = 80, borderSize = 1,
    tabPanel = true, tabIndividualPanels = true, tabBorderSize = 1, tabActiveBorder = "b0a070", tabInactiveBorder = "705030",
    panelGradient = false, panelRound = false, panelTexture = "", borderTexture = "" }
local PANEL, BORDER, TAB_BORDER = "0.341 0.357 0.345 0.800", "0.624 0.537 0.376 0.800", "0.690 0.627 0.439 0.800"

local function Run(client)
    arg = { root, client, nil, "geometry" }
    local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
    local S, M, NS = F.Suite, F.module, F.NS
    NS.Client = { isForever = client == "Forever" }
    for key, value in pairs((Support.CatalogDefaults(root, "chat", nil, NS.Client))) do M.config[key] = value end
    for key, value in pairs(CONFIG) do M.config[key] = value end
    local create = S.CreateTexture
    S.CreateTexture = function(...) return ClientTexture(create(...)) end
    S.ResolveTexture = function(key) return "Media\\" .. key end
    MapkoSkin, NS.Shape = nil, Support.SquareShape(root)
    NS.Skin = Support.SuiteSkinBoundary(root, {}).Skin
    NS.Skin.enabled = true
    M:Enable()
    F.flush()
    local parts = SampleParts(F)
    S.ChatPaintMenuPreview(parts, M.config)

    local views = {}
    for i, view in ipairs({ { "chat", M.visuals[ChatFrame1], M.visuals[ChatFrame1] },
        { "preview", parts.visual, parts.tabs[1].visual } }) do
        local list = { { view[1] .. " background", view[2].panel, PANEL } }
        for side = 1, 4 do list[#list + 1] = { view[1] .. " border " .. side, view[2].edges[side], BORDER } end
        for side = 1, 4 do list[#list + 1] = { view[1] .. " tab border " .. side, view[3].tabEdges[side], TAB_BORDER } end
        views[i] = list
    end
    -- The settings change as the menu changes them; the running chat and the page's preview paint them.
    local function Apply(values)
        for key, value in pairs(values) do M.config[key] = value end
        for _, list in ipairs(views) do for _, region in ipairs(list) do region[2].tints = 0 end end
        M:Refresh()
        F.flush()
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
        S.ChatPaintMenuPreview(parts, M.config)
    end
    -- Every region shows its chosen colour on what its setting asks for (nil: a plain colour), tinted at most `tints`
    -- times by the last paint. borders false: only the background, the borders are off.
    local function Expect(where, tints, panel, borders)
        for _, list in ipairs(views) do
            for i, region in ipairs(list) do
                local name, texture = client .. ", " .. where .. ": the " .. region[1], region[2]
                local image = panel
                if i > 1 then image = borders or nil end
                if i == 1 or borders ~= false then
                    Check(texture.image == image, ("%s shows %s"):format(name, tostring(texture.image)))
                    Check(Drawn(texture) == region[3], ("%s is %s instead of %s"):format(name, Drawn(texture), region[3]))
                    Check(not texture.sliced or texture.image == "Round", name .. " kept the slices of the round shape")
                    Check(texture.tints <= tints, ("%s was tinted %d times"):format(name, texture.tints))
                end
            end
        end
    end

    Apply({})
    Expect("no texture", 0)
    Apply({ panelTexture = "Smooth", borderTexture = "Glow" })
    Expect("textures chosen", 1, "Media\\Smooth", "Media\\Glow")
    Apply({})
    Expect("textures repainted", 1, "Media\\Smooth", "Media\\Glow")
    Apply({ panelTexture = "", borderTexture = "" })
    Expect("textures removed", 1)
    Apply({})
    Expect("repainted without textures", 0)

    -- The border goes together with its texture and comes back plain later.
    Apply({ borderTexture = "Glow" })
    Apply({ borderTexture = "", borderSize = 0, tabBorderSize = 0 })
    Apply({ borderSize = 1, tabBorderSize = 1 })
    Expect("border back without its texture", 0)

    -- Round corners need no border; without the Skin's engine the panel stays a plain colour.
    Apply({ panelRound = true, borderSize = 0, panelTexture = "Smooth" })
    Expect("textured round panel", 1, "Media\\Smooth", false)
    Apply({ panelTexture = "" })
    Expect("round panel without the Skin", 1, nil, false)
    MapkoSkin = SkinEngine()
    Apply({})
    Expect("round panel", 1, "Round", false)
    Apply({ panelTexture = "Smooth" })
    Expect("texture on a round panel", 2, "Media\\Smooth", false)
    Apply({ panelTexture = "" })
    Expect("round panel after a texture", 1, "Round", false)
    Apply({ panelRound = false, borderSize = 1 })
    Expect("square again", 1)
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_texture_tint_contract: " .. checks .. " checks ok")
