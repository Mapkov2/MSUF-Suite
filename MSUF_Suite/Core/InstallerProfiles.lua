local _, Suite = ...
-- Layout profiles and palette choices are independent. Default palettes keep
-- each author's settings; changing colors only restyles the staged copy.
local Picker = {}
Suite.InstallerProfiles = Picker
local Text = Suite.Text
Picker.Palettes = {
    { "authored", "Same as preset" },
    { "midnight", "Midnight Blue" },
    { "midnightDark", "Midnight Dark" },
    { "foreverGlass", "MSUF Forever" },
    { "cleanModern", "Clean Modern" },
    { "classColor", "Class Style" },
}

Picker.DefaultLayout = "preMidnight"
Picker.Layouts = {
    { "preMidnight", "Modern Raid UI", "Dark minimal HUD, compact side panels and narrow action bars." },
    { "blizzard", "MSUF Blizzard", "Gold portraits, centered cooldowns and a familiar Blizzard layout." },
    { "modernDark", "Modern Dark", "Dark unit frames, class colors and square cooldown icons." },
    { "wayfarer", "Wayfarer", "Brass frames, three action rows and a quest tracker below the map." },
    { "nexus", "Nexus", "Central power bar, square portraits and two action rows." },
    { "centered", "Centered UI", "Health, power and actions in one compact stack." },
    { "deck", "Steam Deck", "Large frames, fading chat and a lower-right map." },
    { "glow", "Portrait Focused Glow", "Centered portraits, mirrored health bars and split action bars." },
    { "cinematic", "Cinematic", "Explore with a quiet HUD. Combat or a target brings your bars back." },
    { "yulu", "Yulu Style", "Round class portraits, split action bars and chat at the top left." },
}

function Picker.LayoutName(layout)
    for _, entry in ipairs(Picker.Layouts) do
        if entry[1] == layout then return entry[2] end
    end
    return Picker.Layouts[1][2]
end

-- The layout of a preset key from MSUF's first-run card: the key GetSetupFramePresets supplies, or the name an
-- older host passes. nil for anything else.
function Picker.Find(key)
    if key == "Pre-Midnight" then return Picker.DefaultLayout end
    for _, entry in ipairs(Picker.Layouts) do
        if key == entry[1] or key == entry[2] then return entry[1] end
    end
end

function Picker.HasPaletteChoice(layout)
    return layout == "modernDark"
end

-- Lower the factory HUD by 106 pixels at 1440p, scaled with the viewport.
local function HUDDrop(height, top, reserve)
    local room = math.floor(height / 2) + top - reserve
    return math.max(0, math.min(math.floor(height * 106 / 1440 + .5), room))
end

-- Limit row width on fresh MSUF layouts. Keep overflow for active procs
-- and entries from retained user lists.
local function CompactCooldowns(cd)
    if not cd or cd.raidEssentials == false then return end
    cd.buf_perRow = math.min(cd.buf_perRow or 6, 6)
    cd.uti_perRow = math.min(cd.uti_perRow or 6, 6)
end

local specLayouts = { nexus = true, centered = true, glow = true, cinematic = true }
function Picker.UsesSpecRows(layout, cd)
    return specLayouts[layout] and cd and cd.raidEssentials ~= false and cd.ess_size ~= nil and cd.ess_y ~= nil
end

-- Reserve a fixed lane on each side. Learning a spell must not push the
-- defensive or consumable icons into the adjacent frames.
local function SideRow(cd, prefix, x, y, size)
    local CDM = Suite.CDM
    cd[prefix .. "on"], cd[prefix .. "anchor"] = true, CDM.ANCHOR.FREE + CDM.SLOT_INDEX.ess
    cd[prefix .. "side"], cd[prefix .. "gap"] = CDM.SIDE.BELOW, 0
    cd[prefix .. "x"], cd[prefix .. "y"] = x, y
    cd[prefix .. "grow"], cd[prefix .. "align"] = CDM.GROW.DOWN, CDM.ALIGN.CENTER
    cd[prefix .. "size"], cd[prefix .. "height"], cd[prefix .. "spacing"] = size, 100, 1
    cd[prefix .. "perRow"], cd[prefix .. "maxIcons"] = 4, 0
    cd[prefix .. "cdSize"], cd[prefix .. "stackSize"] = 10, 9
end

-- The CDM owns spells, ranks and build changes. Fit its rows to the
-- authored (already scaled) stack without cutting off excess essentials.
local function FitSpecRows(cd, view, layout)
    local floor, min, max = math.floor, math.min, math.max
    local CDM, oldSize = Suite.CDM, cd.ess_size
    local span = layout == "nexus" and floor(300 * Suite.InstallerLayout.NexusScale(view) + .5)
        or layout == "centered" and 12 * max(16, floor(24 * Suite.InstallerLayout.CompactScale(view) + .5)) + 11
        or 6 * oldSize + 5 * (cd.ess_spacing or 2)
    local count = min(9, max(6, floor((span + 1) / 18)))
    local size = floor((span + 1) / count) - 1
    cd.ess_perRow, cd.ess_maxIcons, cd.ess_spacing, cd.ess_size = count, count, 1, size
    cd.ess_cdSize, cd.ess_stackSize = max(10, floor(size * .45)), max(9, floor(size * .4))
    cd.ess_overflow = CDM.OVERFLOW.OFF + CDM.SLOT_INDEX.uti
    cd.uti_on, cd.uti_perRow, cd.uti_maxIcons, cd.uti_spacing = true, 6, 0, 1
    cd.uti_size, cd.uti_laterSize = min(23, size), min(18, size)
    cd.uti_cdSize, cd.uti_stackSize = 10, 9
    -- Glow carries class power, cast and mana between the two rows.
    cd.uti_gap = layout == "glow" and (cd.uti_gap or 0) + oldSize - size or 3
    cd.buf_on, cd.buf_side, cd.buf_grow = true, CDM.SIDE.ABOVE, CDM.GROW.UP
    cd.buf_keepSlots, cd.buf_centerFirst, cd.buf_showMissing = false, false, false
    cd.buf_perRow, cd.buf_maxIcons, cd.buf_size, cd.buf_spacing = 6, 0, min(22, size), 2
    cd.buf_cdSize, cd.buf_cdY, cd.buf_stackSize, cd.buf_stackPos, cd.buf_stackY = 10, 4, 8, 9, -1
    if layout == "centered" then
        -- The cast is above the player, both action rows and the XP strip.
        cd.buf_gap = -cd.ess_y - floor(150 * Suite.InstallerLayout.CompactScale(view))
    elseif layout ~= "nexus" then
        cd.buf_gap = 4
    end
    local small = min(21, size)
    local x = math.ceil((span + 4 * small + 3) / 2) + 6
    -- Center each lane on Essential's growth edge. The attachment point is
    -- its bottom edge, so a downward row needs one icon height of lift.
    local y = cd.ess_grow == CDM.GROW.UP and 0 or floor(size * (cd.ess_height or 100) / 100 + .5)
    if layout == "nexus" then y = y - max(22, size + 3) end
    SideRow(cd, "def_", -x, y, small)
    SideRow(cd, "ext_", x, y, small)
    if cd.c3_on then
        cd.c3_size, cd.c3_gap, cd.c3_maxIcons = small, 2, 0
        cd.c3_cdSize, cd.c3_stackSize = 10, 9
    end
    if layout == "cinematic" then
        -- Allow for a second utility line above the centered player cast.
        local scale = math.max(.54, min(1.6, view.width / 1880, view.height / 1209))
        local cast = floor(260 * scale + .5) + math.ceil(max(12, floor(14 * scale + .5)) / 2)
        cd.ess_y = max(cd.ess_y, cast + size + cd.uti_size + cd.uti_laterSize + 8 - view.height / 2)
        for _, prefix in ipairs({ "def_", "ext_", "buf_", "c3_" }) do
            for _, key in ipairs({ "vis", "hoverShow", "fadeTime", "hiddenAlpha", "oocAlpha" }) do
                cd[prefix .. key] = cd["ess_" .. key]
            end
        end
    end
end

-- The separate client factories use larger icons and no attached player cast.
function Picker.FitFactoryCooldowns(cd)
    local height = UIParent:GetHeight()
    if not Suite.Finite(height) then return end
    local reserve = 130 + cd.ess_size + cd.uti_gap + cd.uti_size
    cd.ess_y = cd.ess_y - HUDDrop(height, cd.ess_y, reserve)
end

-- Below Essential allow for icons (31), gap (4), Utility including overflow
-- (35 or 43), cast (18) and stance (130). Narrow screens need chat clearance.
local function RaidDrop(view)
    local reserve = view.height < 812 and view.width >= 1200 and 218 or 254
    return HUDDrop(view.height, -152, reserve)
end

-- One column beside the loot stack, above both the party and the full
-- five-row raid. Focus follows the player's top left, even on a short HUD.
function Picker.RaidFocus(f, view, height)
    local compact = view.width < 1500 or view.height < 850
    local edge = (view.width < 1450 or view.height < 850) and 216 or 254
    local playerLeft = (view.width - 287) / 2 - 20 - f.player.width
    f.focus.offsetX = math.max(f.focus.offsetX, edge - playerLeft)
    f.gf_party.offsetX = math.max(f.gf_party.offsetX, 12 - playerLeft)
    -- Loot rolls sit between focus and the grid on compact layouts. Else the
    -- party extends 134 below center and needs 316 free for rolls and chat.
    local drop = RaidDrop(view)
    local gridDrop = compact and 0 or math.min(drop, math.max(0, math.floor(view.height / 2) - 450))
    local lift = drop - gridDrop
    f.focus.offsetY = (compact and 401 or 334 + 5 * (height - 46)) + lift
    if height > 46 then f.gf_party.height = 46 end
    f.gf_party.offsetY = f.gf_party.offsetY + lift
    return gridDrop
end

-- A two-digit minute timer such as 30M can need 14 pixels even at size 6.
-- Use the swipe on smaller icons and keep stacks clear of the timer.
local function FitAuraText(style, size, timer)
    local font = math.max(6, math.floor(size * .45))
    style.cooldownSize, style.stackSize = math.min(style.cooldownSize or 10, font), math.min(style.stackSize or 10, font)
    style.cooldownDecimalSeconds = 0
    if style.showStacks ~= false then
        style.stackAnchor, style.stackX, style.stackY = "BOTTOMRIGHT", 0, 0
        style.cooldownAnchor, style.cooldownX, style.cooldownY = "TOP", 0, 0
    end
    if size < 14 then style[timer], style.showCooldownSwipe = false, true end
end

-- These are the authored Modern Raid UI indicator grids. Keep each spell
-- in its own slot (including optional spells) and preserve squares/borders.
local function FitHealerIcons(si, party, size, bottom)
    FitAuraText(si.style, size, "showCooldownText")
    local pitch = party and 15 or 16
    for _, entries in pairs(si.specs) do
        for _, entry in pairs(entries) do
            local p = entry.placed
            if p and (p.type == "square" or p.type == "icon") then
                local col, row = math.floor(p.x / pitch), math.floor(p.y / pitch)
                -- Timed icons use the cell their shared text was sized for.
                p.size = p.type == "icon" and size or math.min(p.size, size)
                local inset = math.floor((size - p.size) / 2)
                p.anchor, p.x, p.y = "BOTTOMLEFT", 1 + col * (size + 1) + inset, bottom + row * (size + 1) + inset
            end
        end
    end
end

local function FitGroupLane(lane, size, x, y)
    lane.anchor, lane.growth, lane.x, lane.y = "BOTTOMLEFT", "RIGHTUP", x, y
    lane.perRow, lane.size, lane.spacing, lane.iconScale = lane.max, size, 1, 100
    FitAuraText(lane, size, "showCooldown")
    return x + lane.max * (size + 1)
end

local function FitGroupHeader(g, power, font)
    local role = g.roleIcon and font + 1 or 0
    local lead = (g.leaderIcon or g.assistIcon) and font + 1 or 0
    local health = g.showHPText and (g.textRight ~= "NONE" and g.textRight or g.textCenter)
    local hp = math.min(font, g.width < 65 and 8 or 11)
    local right = lead + 1
    local y = math.floor((g.height - power - font) / 2) - 1
    if health and health ~= "NONE" then
        g.textRight, g.textCenter = health, "NONE"
        g.hpOffsetX, g.hpOffsetY, g.hpTextRightFontSize = 0, 0, hp
        g.hpTextRightOffsetX, g.hpTextRightOffsetY = -right, y
        if g.width < 100 then
            g.healthTextDecimals, g.hpTextDecimals = false, false
            if g.width < 65 then g.hpTextRightHidePercentSymbol = true end
        end
        right = right + hp * (health == "DEFICIT" and 5 or g.width < 65 and 2 or g.healthTextDecimals and 4 or 3)
    end
    -- Some layouts inherit global font settings. Own just the cutoff so Core
    -- does not replace the per-cell limit with the global name format.
    g.fontStyle = g.fontStyle or {}
    g.fontStyle.nameFormat, g.fontStyle.nameMaxChars = true, true
    g.nameFontSize, g.nameRightInset = font, right
    g.nameMaxChars = math.max(3, math.floor((g.width - role - right - 5) / (font * .8)))
    g.nameShortenEnabled, g.nameNoEllipsis, g.nameFormat = true, true, "CUT"
    if g.nameAnchor == "CENTER" and right == role + 1 then
        g.nameOffsetX, g.nameOffsetY = 0, y
    else
        g.nameAnchor, g.nameOffsetX, g.nameOffsetY = "TOPLEFT", role + 1, -1
    end
    local icon = g.width < 55 and 8 or font
    g.roleIconAnchor, g.roleIconX, g.roleIconY, g.roleIconSize = "TOPLEFT", 1, -1, icon
    g.leaderIconAnchor, g.leaderIconX, g.leaderIconY, g.leaderIconSize = "TOPRIGHT", -1, -1, icon
    g.assistIconAnchor, g.assistIconX, g.assistIconY, g.assistIconSize = "TOPRIGHT", -1, -1, icon
end

-- The marker and transient status icons use the free end of the aura row.
-- Status labels stay in the header, never over a debuff or a healer icon.
local function FitGroupStatus(g, x, y, size, font)
    local badge = math.min(12, size)
    if g.width - x >= 16 then badge = math.min(badge, math.floor((g.width - x) / 2) - 1) end
    local slots = math.floor((g.width - x) / (badge + 1))
    -- Keep the permanent subgroup number apart from a simultaneous raid marker.
    local first = g.showGroupNumber and 1 or 0
    if g.showGroupNumber then
        g.groupNumberAnchor, g.groupNumberX, g.groupNumberY, g.groupNumberSize = "BOTTOMRIGHT", -1, y, badge
        slots = slots - 1
    end
    local left = g.roleIcon and g.roleIconSize + 1 or 0
    local right = (g.leaderIcon or g.assistIcon) and g.leaderIconSize + 1 or 0
    local pitch = math.floor((g.width - 2 - left - right) / math.max(1, 6 - slots))
    local topSize = math.min(font, pitch)
    for index, key in ipairs({"raidMarker", "readyCheck", "resurrect", "summon", "phase", "pvpIcon"}) do
        local field = (key == "resurrect" or key == "summon" or key == "phase") and key .. "IconSize" or key .. "Size"
        if index <= slots then
            g[key .. "Anchor"], g[key .. "X"], g[key .. "Y"] = "BOTTOMRIGHT", -1 - (first + index - 1) * (badge + 1), y
            g[field] = badge
        else
            local col = index - slots - 1
            g[key .. "Anchor"], g[key .. "X"], g[key .. "Y"] = "TOPRIGHT", -1 - right - col * pitch, -1
            g[field] = topSize
        end
    end
    for _, key in ipairs({"status", "statusGhost", "statusAFK", "statusDND", "statusAFKTimer", "statusConsumption"}) do
        g[key .. "TextAnchor"], g[key .. "TextSize"] = "TOP", font
        g[key .. "OffsetX"], g[key .. "OffsetY"] = 0, -1
    end
end

local function FitGroup(g, party)
    local a = g and g.auras
    if not (a and a.buff and a.debuff and a.externals and g.height and g.width) then return end
    -- The offsets already use the selected viewport. In particular Forever
    -- must not scale them again from the factory capture's screen height.
    g.screenPositionHeight, g.screenPositionMode = nil, nil
    local buff, debuff, external = a.buff, a.debuff, a.externals
    buff.max, debuff.max, external.max = math.max(1, buff.max), math.max(1, debuff.max), math.max(1, external.max)
    local power = g.powerBarEnabled and g.powerHeight or 0
    local font = math.min(g.nameFontSize, g.width < 65 and 9 or 12)
    local header = g.nameBarEnabled and g.nameBarHeight or font + 1
    local bottom = power + 1
    local si = g.spellIndicators
    local rows = si and si.enabled and (party and 1 or 2) or 0
    local split = g.nameBarEnabled and g.height >= 31 or debuff.max >= 5
    local columns = buff.max + debuff.max + external.max + 1
    if split then
        columns = g.nameBarEnabled and math.max(buff.max + 1, debuff.max + external.max) or math.max(debuff.max, buff.max + external.max + 1)
    end
    local height = math.floor((g.height - header - bottom) / (rows + (split and 2 or 1))) - 1
    local size = math.min(height, math.floor((g.width - 1) / columns) - 1, party and 18 or 16)
    if columns == 4 and (g.width < 55 or g.showGroupNumber) then size = math.min(size, math.floor((g.width - 17) / 3) - 1) end
    if rows > 0 then
        local icon = math.min(height, math.floor((g.width - 1) / (party and 10 or 5)) - 1)
        FitHealerIcons(si, party, icon, bottom)
        bottom = bottom + rows * (icon + 1)
    end
    local x = FitGroupLane(debuff, size, 1, bottom)
    if split and not g.nameBarEnabled then x, bottom = 1, bottom + size + 1 end
    x = FitGroupLane(external, size, x, bottom)
    if split and g.nameBarEnabled then x, bottom = 1, bottom + size + 1 end
    x = FitGroupLane(buff, size, x, bottom)
    FitGroupHeader(g, g.powerBarDetached and 0 or power, font)
    FitGroupStatus(g, x, bottom, size, font)
end

-- Native frame presets can also come from the host or a nested export.
-- Normalize the private setup copy once. Never touch the current profile.
local FONT_SCOPES = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget",
    "boss", "arena", "nameplates", "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
function Picker.UseSharedFont(frames)
    local general = frames.general
    if general then general._fontScopeKey, general.menuFontKey = "shared", "GLOBAL" end
    for _, key in ipairs(FONT_SCOPES) do
        local unit = frames[key]
        if unit then
            -- A class-colored group name is part of the layout. It must not
            -- take ownership of the font face, size, outline or shadow.
            local classNames = unit.fontOverride and unit.nameColorMode == "CLASS" and key:sub(1, 3) == "gf_"
            unit.fontKey, unit.fontOverride, unit.fontStyle = nil, false, nil
            if classNames and general and not general.nameClassColor then unit.fontStyle = { nameColorMode = true } end
        end
    end
end

-- Older hosts couple each group's name cutoff to its entire font override.
-- Keep the shared font and use the narrowest fitted header on those hosts.
local function FitSharedNameLimit(frames)
    local general = frames.general
    if not general or Suite.HostBridge.HasScopedFrameFonts() then return end
    local limit
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local group = frames[key]
        local count = group and group.nameShortenEnabled and group.nameMaxChars
        if count and count > 0 and (not limit or count < limit) then limit = count end
    end
    if limit then
        frames.shortenNames, general.shortenNameMaxChars = true, limit
        general.shortenNameClipSide, general.shortenNameShowDots = "RIGHT", false
    end
end

-- These rows belong to the factory copy. Keep the preset's filters, timers
-- and colours, and fit both directions of growth inside the available space.
local function PairRows(lane, count, size, y)
    local row, shared = lane.layout, lane.layoutShared
    lane.overrideLayout, lane.overrideSharedLayout = true, true
    row.buffAnchor, row.debuffAnchor = "TOPRIGHT", "TOPLEFT"
    row.buffGroupIconSize, row.debuffGroupIconSize = size, size
    row.buffIconHeightPercent, row.debuffIconHeightPercent = 100, 100
    row.buffSpacing, row.debuffSpacing = 2, 2
    -- A 14px inherited timer would be wider than a compact icon.
    local text = math.max(6, math.floor(size * .45))
    for _, kind in ipairs({ "buff", "debuff" }) do
        row[kind .. "CooldownTextSize"] = math.min(row[kind .. "CooldownTextSize"] or text, text)
        row[kind .. "StackTextSize"] = math.min(row[kind .. "StackTextSize"] or text, text)
        shared[kind .. "CooldownDecimalSeconds"] = 0
        shared[kind .. "CooldownTextAnchor"] = "TOP"
        shared[kind .. "StackCountAnchor"] = "BOTTOMRIGHT"
        if size < 14 then
            shared[kind .. "ShowCooldownText"] = false
            shared[kind .. "ShowCooldownSwipe"] = true
        end
    end
    row.buffGroupOffsetX, row.debuffGroupOffsetX = 0, 0
    row.buffGroupOffsetY, row.debuffGroupOffsetY = y, y
    shared.buffGrowthX, shared.debuffGrowthX = "LEFT", "RIGHT"
    shared.buffGrowthY, shared.debuffGrowthY = "DOWN", "DOWN"
    shared.buffPerRow, shared.debuffPerRow = count, count
    shared.maxBuffs, shared.maxDebuffs = count, count
    return row
end

local function FitPetAuras(units, pet, layout)
    -- An unconfigured pet otherwise inherits a player-sized twelve-icon lane.
    local lane = units.pet
    if not pet or pet.enabled == false or not pet.width or not pet.height or lane and (lane.overrideLayout or lane.overrideSharedLayout) then return end
    lane = lane or {}
    units.pet = lane
    lane.layout, lane.layoutShared = lane.layout or {}, lane.layoutShared or {}
    if layout == "wayfarer" then
        -- The player and raid occupy the rows above and below the pet.
        local row = PairRows(lane, 2, 12, 0)
        row.buffGroupOffsetX, row.debuffGroupOffsetX = 29, -29
    elseif layout == "modernDark" or layout == "yulu" then
        -- Keep the external name clear. On narrow Modern Dark only one
        -- pair fits between the pet and the left edge of the action bars.
        local row = PairRows(lane, 2, 10, 0)
        row.buffAnchor = "TOPLEFT"
        row.debuffGroupOffsetX = pet.width + 3
        row.buffGroupOffsetX = layout == "modernDark" and pet.width + 3 or pet.width + 27
        if layout == "modernDark" then row.buffGroupOffsetY = 12 end
    else
        local size = math.min(14, math.floor((pet.width - 8) / 4))
        if layout == "glow" then size = 10 end
        PairRows(lane, 2, size, layout == "glow" and size + 2 or -pet.height - 3)
    end
end

function Picker.FitUnitDetails(frames, layout)
    local g = frames.general
    if layout == "blizzard" and g then
        -- A separate label below the cast would cover the next boss name
        -- and the first row of target auras.
        if g.bossCastSpellNamePosition == "BELOW" then g.bossCastSpellNamePosition = "LEFT" end
        if g.castbarTargetSpellNamePosition == "BELOW" then g.castbarTargetSpellNamePosition = "LEFT" end
    elseif g and g.castbarTargetIconSize and g.castbarTargetBarHeight
        and layout ~= "modernDark" and (g.castbarTargetIconSize > g.castbarTargetBarHeight
            or g.castbarTargetIconOffsetY and g.castbarTargetIconOffsetY ~= 0) then
        -- Only Modern Dark reserves space for the tall, offset spell icon.
        g.castbarTargetIconSize = math.min(g.castbarTargetIconSize, g.castbarTargetBarHeight)
        g.castbarTargetIconOffsetY = 0
    end
    local units = frames.auras3 and frames.auras3.perUnit
    if not units then return end
    FitPetAuras(units, frames.pet, layout)
    if layout == "centered" and units.player then
        -- Place both lanes inside the gap from the detached cast to the class bar.
        local row, player = units.player.layout, frames.player
        local y = math.floor(g.castbarPlayerOffsetY - player.offsetY - (player.height + g.castbarPlayerBarHeight) / 2 - 2)
        row.buffGroupOffsetY, row.debuffGroupOffsetY = y, y
    elseif layout == "wayfarer" and units.player then
        -- Leave the rightmost 48 pixels free for the focus frame.
        local row = units.player.layout
        row.buffGroupIconSize, row.debuffGroupIconSize = 22, 22
        row.buffSpacing, row.debuffSpacing, row.debuffGroupOffsetX = 2, 2, -52
    elseif layout == "blizzard" then
        -- Name above, portrait to the right. Only the space below the
        -- target cast and to the left of the boss stack is actually free.
        if units.target then
            local y = -frames.target.height - (frames.general.castbarTargetBarHeight or 18) - 9
            PairRows(units.target, 3, 17, y)
        end
        for i = 1, 5 do
            local lane = units["boss" .. i]
            if lane then
                local row = PairRows(lane, 3, 13, 0)
                row.buffAnchor, row.buffGroupOffsetX, row.debuffGroupOffsetX = "TOPLEFT", -48, -48
                row.debuffGroupOffsetY = -15
            end
        end
    elseif layout == "yulu" and frames.boss then
        -- Horizontal stack. Each boss gets two rows below its own cast.
        local size = math.min(16, math.floor((frames.boss.width - 4) / 3))
        local y = -frames.boss.height - frames.general.bossCastbarHeight - 6
        for i = 1, 5 do
            local lane = units["boss" .. i]
            if lane then
                local row = PairRows(lane, 3, size, y)
                row.debuffGroupOffsetY = y - size - 2
            end
        end
    end
end

local function FrameFit(layout, view)
    local Layout = Suite.InstallerLayout
    if layout == "sha" then return Suite.InstallerSha.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "yulu" then return Suite.InstallerYulu.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "cinematic" then return Suite.InstallerCinematic.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if layout == "glow" then return Suite.InstallerGlow.Frames, view or Suite.InstallerPreviewModel.Viewport() end
    if Layout.IsCompact(layout) then return Layout.CompactFrames, view or Suite.InstallerPreviewModel.Viewport() end
    if not view then return end
    if layout == "wayfarer" and Suite.Client.isForever then return Suite.Presets.CopyCombatText, layout end
    if layout == "modernDark" then return Layout.ModernFrames, view end
    if layout == "blizzard" then return Suite.Presets.BlizzardFrames, view end
    if layout == "preMidnight" then return Suite.Presets.RaidFrames, view end
end

-- Apply the exact same final geometry to the setup card, preview and install.
-- Wayfarer and full-scale Nexus can otherwise return the cached source itself.
function Picker.FitFrames(source, request)
    if not source then return end
    local layout, view = request.layout, request.view or request
    local transform, options = FrameFit(layout, view)
    if layout == "nexus" then
        transform, options = Suite.InstallerLayout.NexusFrames, request.scale or Suite.InstallerLayout.NexusScale(view)
    end
    local frames = transform and transform(source, options) or source
    if frames == source then frames = Suite.CopyValue(source) end
    if layout == "preMidnight" then Suite.InstallerRaid.Opponents(frames, view, PairRows) end
    local boss = frames.boss
    if layout == "blizzard" and boss and boss.portraitMode == "RIGHT" then
        -- A full-sized elite dragon exceeds the fitted 62px row pitch.
        boss.portraitSizeOverride, boss.portraitWidth, boss.portraitHeight = 40, 40, 40
        boss.portraitOffsetX, boss.portraitOffsetY = -8, 3
    end
    Picker.FitUnitDetails(frames, layout)
    Picker.UseSharedFont(frames)
    FitGroup(frames.gf_party, true)
    FitGroup(frames.gf_raid, false)
    FitGroup(frames.gf_mythicraid, false)
    FitSharedNameLimit(frames)
    if not request.newProfile then Suite.InstallerAnchors.Frames(frames, layout, view) end
    return frames
end

-- The standalone frame factory keeps the center free and has no panels on
-- the right. Restore the authored anchors on the fitted copy only. Its bar
-- colors, gameplay settings and UI scale remain the Core factory's.
function Picker.FitNewProfile(source)
    local frame = {}
    for _, key in ipairs({ "general", "bars", "player", "target", "targettarget", "focus", "boss", "arena", "pet", "auras3",
        "gf_party", "gf_raid", "gf_mythicraid" }) do frame[key] = source[key] end
    local view = Suite.InstallerPreviewModel.Viewport()
    local f = Picker.FitFrames(frame, { layout = Picker.DefaultLayout, view = view, newProfile = true })
    local g, bars = f.general, f.bars
    g.anchorName, g.anchorToCooldown = "EssentialCooldownViewer", true
    g.castbarPlayerAnchorToUtility, g.castbarPlayerMatchWidth = true, "utility"
    g.castbarPlayerDetached, g.castbarPlayerOffsetY = false, 0
    bars.classPowerAnchorToCooldown, bars.classPowerOffsetX, bars.classPowerOffsetY = true, 0, -7
    bars.classPowerWidthMode, bars.detachedPowerBarWidthMode = "cooldown", "cooldown"
    for _, unit in ipairs({ "player", "target" }) do
        local row = f[unit]
        row.anchorFrameName, row.anchorToUnitframe = g.anchorName, "GLOBAL"
        row.cooldownAnchorFrameTop = true
        row.offsetX, row.offsetY = unit == "player" and 0 or -1, -.5
    end
    Suite.InstallerAnchors.Frames(f, Picker.DefaultLayout, view)
    if Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") then
        g.unitTooltipProvider, g.unitTooltipAnchor = "MSUF", "CURSOR"
    end
    return f
end

-- Only edit private setup copies, before the installer's module choices.
local function SetupGroupTools(m, layout)
    local dark, raid = layout == "modernDark", layout == "preMidnight"
    local nexus, wayfarer = layout == "nexus", layout == "wayfarer"
    local reminders = m.buffReminders
    if reminders then
        reminders.enabled = true
        if dark or layout == "blizzard" then
            reminders.point, reminders.x, reminders.y = 3, 16, -8
            reminders.size, reminders.spacing, reminders.columns, reminders.countSize = 24, 3, 6, 11
            reminders.classBuff, reminders.classReminders, reminders.personalBuffWarningSeconds = true, true, 30
            reminders.groupBuff, reminders.onlyInRange, reminders.consumable_showWorld = true, true, false
            if Suite.Client.isForever then reminders.foreverWellFed, reminders.foreverWeaponImbues = true, true end
        end
        if raid or dark or nexus or wayfarer or layout == "glow" then
            reminders.readyCheckIssues, reminders.readyCheckSize = true, 14
        end
    end
    local battle = m.battleRes
    if Suite.Client.isForever then
        if battle then battle.enabled = false end
        return
    end
    if m.groupFinderExitReminder and (raid or nexus) then m.groupFinderExitReminder.enabled = true end
    if battle and (dark or nexus or wayfarer or layout == "blizzard" or layout == "centered") then
        battle.enabled, battle.visibility, battle.textOnly, battle.textFormat = true, 1, true, 2
        battle.width, battle.height, battle.scale, battle.fontSize = 86, 16, 100, 11
        battle.anchorTarget, battle.point, battle.x, battle.y = 2, 7, 12, 180
    end
end

function Picker.SetupUtilities(m, layout)
    if not Picker.Find(layout) then return end
    SetupGroupTools(m, layout)
    if m.bags then m.bags.showRecent, m.bags.showRecentGains, m.bags.desaturateJunk = true, true, true end
    if m.characterPanel then m.characterPanel.currencyCaps = true end
    if m.merchantQuestNeeds then m.merchantQuestNeeds.enabled = true end
    if m.keyAudit then m.keyAudit.enabled, m.keyAudit.onlyIssues = true, true end
    if m.dailyComfort then m.dailyComfort.rememberMapView = true end

    local dark, cinematic = layout == "modernDark", layout == "cinematic"
    if dark and m.damageMeter then m.damageMeter.inlineRecap = true end
    if (dark or layout == "preMidnight") and m.chat then m.chat.copyOnTimestamp = true end
    if layout == "wayfarer" and m.waypointLists then m.waypointLists.enabled = true end
    if layout == "glow" and m.lootRolls then m.lootRolls.highlightExtremeRolls = true end
    if cinematic and m.lootWindow then
        -- Filtered loot notices already provide the personal gain feed.
        local loot = m.lootWindow
        loot.enabled, loot.window, loot.feed = true, true, false
        loot.fadeIn, loot.fadeOut = .2, .35
    end
    local q = m.objectives
    if q and (dark or layout == "blizzard") then
        q.groupQuestsByHeader, q.questCurrentZoneFirst, q.groupReadyQuests = true, true, true
    elseif q and (layout == "deck" or cinematic or layout == "centered") then
        q.focusQuestInCombat = true
        q.collapseInCity = layout ~= "centered"
    end
    local t = m.tooltipDetails
    if t and (layout == "blizzard" or layout == "glow" or layout == "centered") then
        t.enabled, t.target, t.selfTarget, t.unitClassification = true, true, true, true
        t.inspectHovered, t.spec, t.itemLevel, t.guildRank, t.titles = false, false, false, false, false
        t.unitMount, t.unitMountOwned, t.ownedMount, t.mythicForces = false, false, false, false
    end
end

-- Keep the second row clear of the first boss even on short widescreen windows.
function Picker.DarkBossLeft(view)
    return math.min(506, view.width - 628)
end

-- Keep the expanded Modern Raid UI rows clear of the raid grid and class bars.
function Picker.RaidEssentialY(view, base)
    local y = base - RaidDrop(view)
    return view.height < 812 and math.max(y, 218 - math.floor(view.height / 2)) or y
end

local function FitRaidCooldowns(cd, view)
    if not cd or not cd.ess_y then return end
    cd.ess_y = Picker.RaidEssentialY(view, cd.ess_y)
    -- Keep the player anchors and the 287-wide Essential / power stack.
    -- Defensives wrap up from health. Potions and racials wrap down from
    -- the left edge, within the 42 units reserved before the pet frame.
    cd.def_perRow, cd.def_laterSize = 6, 18
    cd.ext_perRow, cd.ext_size, cd.ext_laterSize = 6, 22, 18
    cd.uti_laterSize = 19
    if view.height < 740 then cd.def_size, cd.def_laterSize = 18, 15 end
    if cd.raidEssentials ~= false then
        -- Separate the timer from bottom-right stacks above the power bars.
        local narrow = view.width < 1200
        cd.buf_size, cd.buf_spacing, cd.buf_gap = narrow and 20 or 22, 2, 32
        cd.buf_cdSize, cd.buf_cdY = 10, 4
        cd.buf_stackSize, cd.buf_stackPos, cd.buf_stackY = narrow and 8 or 9, 9, -1
    elseif view.width < 1200 then
        cd.buf_size = 20
    end
    if view.height < 812 then
        cd.uti_size, cd.uti_laterSize = 17, 17
    end
end

function Picker.FitUtilities(m, view, layout)
    CompactCooldowns(m.cooldownManager)
    if layout == "preMidnight" then return FitRaidCooldowns(m.cooldownManager, view) end
    if Picker.UsesSpecRows(layout, m.cooldownManager) then FitSpecRows(m.cooldownManager, view, layout) end
    local battle, data = m.battleRes, m.dataTexts
    if layout == "nexus" and battle and data and data.bar1Y and data.bar1Height and not Suite.Client.isForever then
        -- The loot rolls use the chat header. Follow the scaled footer instead.
        battle.anchorTarget, battle.point = 1, 9
        battle.x, battle.y = data.bar1X, data.bar1Y + data.bar1Height + 4
    end
    local row, xp = m.buffReminders, m.xpBar
    -- Older previews may have no XP geometry. Reserve the strip even if
    -- reminders are unchecked so re-enabling them doesn't cover the loot.
    if layout ~= "modernDark" and layout ~= "blizzard" then return end
    if not row or row.point ~= 3 or not xp or not xp.width then return end
    local width = row.columns * (row.size + row.spacing) - row.spacing
    local edge = math.floor((view.width - xp.width) / 2)
    if layout == "modernDark" then
        local toast = m.lootToastFilter
        -- Reserve the whole personal loot stack plus six units on either side.
        local left = toast and toast.x and toast.scale and math.ceil((toast.x + 258) * toast.scale / 100) or 0
        edge = math.max(edge, left + width + 12)
        xp.width = math.min(xp.width, math.max(300, math.floor(view.width - 2 * edge)))
        if Suite.Presets.CompactDark(view) then edge = math.min(edge, Picker.DarkBossLeft(view)) end
    end
    row.x = edge - width - 6
end

function Picker.LookLabel(look)
    for _, choice in ipairs(Picker.Palettes) do
        if choice[1] == look then return Text(choice[2]) end
    end
    return Text(Picker.Palettes[1][2])
end

function Picker.NextFactoryName(base, preview)
    local name, index = base, 2
    local skin = not preview or Suite.Client.IsAddOnLoaded("MSUF_Suite_Skin")
    while Suite.Database.HasProfile(name) or Suite.HostBridge.FrameProfile(name) or skin and Suite.SuiteProfiles.SkinProfileExists(name) do
        local number = " " .. index
        -- A long name gives up whole letters for its number.
        while #base + #number > Suite.Database.MAX_PROFILE_NAME_BYTES do base = base:gsub("[^\128-\191][\128-\191]*$", "") end
        name = base .. number
        index = index + 1
    end
    return name
end

-- The module profile may still be catching up with the current Core frames.
-- Read both the switch and the user's lists from the same profile.
function Picker.CurrentCooldowns()
    local db, name = Suite.Database, Suite.HostBridge.ActiveFrameProfileName()
    local active = db.ReadProfile(name and db.HasProfile(name) and name or db.GetActiveProfileName())
    return active and active.suite and active.suite.modules and active.suite.modules.cooldownManager
end

function Picker.PrepareCooldowns(cooldowns, selected, keepFrames, useRaidEssentials, factory)
    if cooldowns then
        cooldowns.raidEssentials = useRaidEssentials
        if not keepFrames and useRaidEssentials == false and (selected == Picker.DefaultLayout or specLayouts[selected]) then
            -- Explicit target DoT lists take priority even with the guide disabled.
            cooldowns.c3_on, cooldowns.listsData, cooldowns.spellsData = false, "", ""
            return
        end
        if specLayouts[selected] and useRaidEssentials and not keepFrames then
            -- A new named profile starts with this client's guide, not the last
            -- profile's manual lists. Only installation needs the real DoT keys.
            if factory then
                local raid = factory(Picker.DefaultLayout, true)
                local source = raid and raid.suite.modules.cooldownManager
                if source and source.c3_on then
                    cooldowns.listsData, cooldowns.spellsData = source.listsData, source.spellsData
                    for key, value in pairs(source) do
                        if key:sub(1, 3) == "c3_" then cooldowns[key] = value end
                    end
                end
            end
            return
        end
        if keepFrames or Suite.InstallerLayout.IsCompact(selected) or selected == "wayfarer" or selected == "modernDark"
            or selected == "nexus" or selected == "sha" or selected == "yulu" or selected == "glow" or selected == "cinematic" then
            local old = Picker.CurrentCooldowns()
            if keepFrames and selected == Picker.DefaultLayout and useRaidEssentials == false then
                cooldowns.c3_on = old and old.c3_on == true or false
                cooldowns.listsData, cooldowns.spellsData = "", ""
            end
            if old and type(old.listsData) == "string" then cooldowns.listsData = old.listsData end
            if old and type(old.spellsData) == "string" then cooldowns.spellsData = old.spellsData end
        end
    end
end

-- At login, give a visible MSUF welcome/Quick Setup/import priority.
local function HostFirstRunPending()
    return Suite.Host.build == "Classic" and Suite.HostBridge.FirstRunVisible() or false
end
local reservedSession
local function FinishReservedQuickSetup()
    if Suite.Suite.started and not Suite.InCombat() and reservedSession then Picker.MaybeShow("login") end
end
function Picker.OfferQuickSetup(session)
    local Installer = Suite.Installer
    if Installer.IsOpen() then return true end
    if not Installer.IsFirstRunPending() then return false end
    if not Suite.Suite.started or Suite.InCombat() then
        reservedSession = session
        if Suite.Suite.started then
            Suite.CombatGate.RunOrDefer("suite:startup-installer", FinishReservedQuickSetup)
        end
        return true
    end
    reservedSession = nil
    return Installer.Open(nil, false, Picker.DefaultLayout, session)
end
function Picker.IsEditorPending()
    local pending = Suite.RootDB and Suite.RootDB.installerEditor
    if type(pending) ~= "table" then return false end
    local _, guid = Suite.Database.GetCharacterInstallationStatus()
    return guid ~= nil and pending.guid == guid
end
function Picker.ReserveFirstRun()
    local Installer = Suite.Installer
    if reservedSession or Installer.IsOpen() or not Installer.IsFirstRunPending()
        or Suite.SuiteProfiles.NewCharacterDefault() then return false end
    return Suite.HostBridge.OpenUnitFrameSetup(true, Picker.OfferQuickSetup) == true
end
function Picker.MaybeShow(reason)
    local Installer, DB = Suite.Installer, Suite.Database
    if not IsLoggedIn() or Installer.IsOpen() then return false end
    local pending = Suite.RootDB and Suite.RootDB.installerEditor
    if reason == "login" and type(pending) == "table" then
        if Suite.InCombat() then return false end
        local _, guid = DB.GetCharacterInstallationStatus()
        if guid and pending.guid == guid then
            Suite.RootDB.installerEditor = nil
            if pending.profile == DB.GetActiveProfileName() then return Suite.Menu.Open() end
        end
    end
    if reason == "login" and reservedSession then
        if Suite.InCombat() then return false end
        local session = reservedSession
        reservedSession = nil
        return Installer.IsFirstRunPending() and Installer.Open(nil, false, Picker.DefaultLayout, session) or false
    end
    if Suite.SuiteProfiles.NewCharacterDefault() then DB.SetCharacterInstallationStatus("complete") return false end
    if not Installer.IsFirstRunPending() or (reason == "login" and HostFirstRunPending()) then return false end
    if reason == "login" then
        local offer = Suite.HostBridge.OpenUnitFrameSetup(true, Picker.OfferQuickSetup)
        if offer ~= nil then if not offer then Installer.deferred = true end return offer end
        if Suite.Client.isForever and Suite.HostBridge.HasFreshFrameSetup() then return Installer.Open() end
        local opened = Suite.HostBridge.OpenUnitFrameSetup(true)
        if opened ~= nil then return opened or Installer.Open(nil, true) end
    end
    return Installer.OpenKeepingFramesInUse()
end
