local _, Suite = ...
-- Keep the corners and the dark inner line at a constant size as panels
-- resize. The middle stays empty so a transparent host stays transparent.
local TEXTURE = "Interface\\AddOns\\MSUF_Suite\\Media\\GlowTrim.tga"
local U, V = { 0, 24/256, 232/256, 1 }, { 0, 24/64, 40/64, 1 }
local X, Y = { "LEFT", "LEFT", "RIGHT", "RIGHT" }, { "TOP", "TOP", "BOTTOM", "BOTTOM" }

local function Fit(owner, parent, box, small)
    local inset, reach = small and 5 or 7, small and 4 or 5
    local offset = { -reach, inset, -inset, reach }
    local edges = owner.glowEdges or {}
    local i = 0
    for y = 1, 3 do
        for x = 1, 3 do
            if x ~= 2 or y ~= 2 then
                i = i + 1
                local edge = edges[i]
                if not edge then
                    edge = parent:CreateTexture(nil, "OVERLAY", nil, 6)
                    edge:SetTexture(TEXTURE)
                    edge:SetTexCoord(U[x], U[x+1], V[y], V[y+1])
                    edges[i] = edge
                end
                edge:ClearAllPoints()
                edge:SetPoint("TOPLEFT", box, Y[y] .. X[x], offset[x], -offset[y])
                edge:SetPoint("BOTTOMRIGHT", box, Y[y+1] .. X[x+1], offset[x+1], -offset[y+1])
            end
        end
    end
    edges.box, owner.glowEdges = box, edges
    return edges
end

function Suite.PaintGlowBorder(owner, parent, box, enabled, small)
    local preset = Suite.DB and Suite.DB.suite and Suite.DB.suite.resetPreset
    local show = enabled and preset and preset.layout == "glow" or false
    local edges = owner.glowEdges
    if show and (not edges or edges.box ~= box) then edges = Fit(owner, parent, box, small) end
    if not edges or edges.shown == show then return end
    for i = 1, #edges do edges[i]:SetShown(show) end
    edges.shown = show
end
